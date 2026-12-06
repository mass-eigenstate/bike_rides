import BikeRidesCore
import Testing

@Suite("CSV Codec Tests")
struct CSVCodecTests {
    @Test("RFC 4180 round-trip preserves commas, quotes, indoor/outdoor, and Strava URLs")
    func roundTripWithSpecialCharacters() throws {
        let rides = [
            Ride(
                date: try #require(RideDate(year: 2026, month: 8, day: 14)),
                rider: "Mike O'Connor",
                environment: .outdoor,
                startLocation: "Marin Headlands, CA",
                bike: "Specialized \"Tarmac\" SL8",
                distanceMiles: 42.5,
                elevationFeet: 3450,
                elapsedMinutes: 150,
                stravaURL: "https://www.strava.com/activities/112233"
            ),
            Ride(
                date: try #require(RideDate(year: 2026, month: 8, day: 15)),
                rider: "Sarah",
                environment: .indoor,
                startLocation: "Home, Studio",
                bike: "Zwift Ride",
                distanceMiles: 18.25,
                elevationFeet: 620.5,
                elapsedMinutes: 55,
                stravaURL: ""
            ),
        ]

        let csv = CSVCodec.encode(rides)
        #expect(csv.contains("\"Marin Headlands, CA\""))
        #expect(csv.contains("\"Specialized \"\"Tarmac\"\" SL8\""))
        #expect(csv.contains("17.00")) // 42.5 mi / 2.5 hr = 17.00 mph

        let decoded = try CSVCodec.decode(csv)
        #expect(decoded.issues.isEmpty)
        #expect(decoded.rides.count == 2)

        #expect(decoded.rides[0].date == rides[0].date)
        #expect(decoded.rides[0].rider == rides[0].rider)
        #expect(decoded.rides[0].environment == .outdoor)
        #expect(decoded.rides[0].startLocation == "Marin Headlands, CA")
        #expect(decoded.rides[0].bike == "Specialized \"Tarmac\" SL8")
        #expect(abs(decoded.rides[0].distanceMiles - 42.5) < 0.0001)
        #expect(abs(decoded.rides[0].elevationFeet - 3450.0) < 0.0001)
        #expect(decoded.rides[0].elapsedMinutes == 150)
        #expect(decoded.rides[0].stravaURL == "https://www.strava.com/activities/112233")

        #expect(decoded.rides[1].environment == .indoor)
        #expect(decoded.rides[1].startLocation == "Home, Studio")
        #expect(decoded.rides[1].stravaURL == "")
    }

    @Test("Flexible header aliases, UTF-8 BOM, CRLF, and varied duration formats decode cleanly")
    func flexibleImport() throws {
        let csv = "\u{FEFF}" + [
            "Ride Date,Person,Indoor,Location,Bicycle,Miles,Climbed,Duration,Link",
            "7/4/2026,Alex,No,Park Gate,Trek Emonda,24.5 mi,\"1,250 ft\",1:30:20,https://strava.com/activities/1",
            "2026-07-05,Jamie,Yes,Living Room,Peloton,12,300,45m,",
            "2026/07/06,Sam,false,River Trail,Gravel Bike,30,800,2h 10m,https://strava.com/activities/3",
        ].joined(separator: "\r\n")

        let decoded = try CSVCodec.decode(csv)
        #expect(decoded.issues.isEmpty)
        try #require(decoded.rides.count == 3)

        #expect(decoded.rides[0].date == RideDate(year: 2026, month: 7, day: 4))
        #expect(decoded.rides[0].rider == "Alex")
        #expect(decoded.rides[0].environment == .outdoor)
        #expect(decoded.rides[0].distanceMiles == 24.5)
        #expect(decoded.rides[0].elevationFeet == 1250)
        #expect(decoded.rides[0].elapsedMinutes == 90)

        #expect(decoded.rides[1].environment == .indoor)
        #expect(decoded.rides[1].elapsedMinutes == 45)

        #expect(decoded.rides[2].environment == .outdoor)
        #expect(decoded.rides[2].elapsedMinutes == 130)
    }

    @Test("Malformed rows produce warnings while valid rows still import")
    func partialWarnings() throws {
        let csv = """
        Date,Rider,Distance (mi),Elapsed Time (HH:MM),Strava URL
        2026-05-01,Alex,20,1:00,https://strava.com/activities/10
        bad-date,Alex,15,0:45,
        2026-05-03,Sam,18,1:00,not-a-valid-url
        """

        let decoded = try CSVCodec.decode(csv)
        #expect(decoded.rides.count == 2)
        #expect(decoded.issues.count == 2)
        #expect(decoded.issues[0].lineNumber == 3)
        #expect(decoded.issues[1].lineNumber == 4)
        #expect(decoded.rides[1].stravaURL == "")
    }

    @Test("Missing required columns throws structured CSVCodecError")
    func missingRequiredColumns() {
        let csv = "Rider,Bike\nAlex,Trek\n"
        #expect(throws: CSVCodecError.missingRequiredColumns(["Date", "Distance"])) {
            try CSVCodec.decode(csv)
        }
    }

    @Test("Elapsed time parser supports H:MM, H:MM:SS, Xh Ym, and plain minutes")
    func elapsedTimeParser() {
        #expect(CSVCodec.parseElapsedMinutes("1:35") == 95)
        #expect(CSVCodec.parseElapsedMinutes("0:45") == 45)
        #expect(CSVCodec.parseElapsedMinutes("1:35:45") == 96) // rounds to nearest minute
        #expect(CSVCodec.parseElapsedMinutes("2h 15m") == 135)
        #expect(CSVCodec.parseElapsedMinutes("2h") == 120)
        #expect(CSVCodec.parseElapsedMinutes("50m") == 50)
        #expect(CSVCodec.parseElapsedMinutes("95") == 95)
        #expect(CSVCodec.parseElapsedMinutes("invalid") == nil)
        #expect(CSVCodec.parseElapsedMinutes("inf") == nil)
        #expect(CSVCodec.parseElapsedMinutes("nan") == nil)
        #expect(CSVCodec.parseElapsedMinutes("1e30") == nil)
        #expect(CSVCodec.parseElapsedMinutes("999999999999999999:00") == nil)
        #expect(CSVCodec.parseElapsedMinutes("999999999999999999h 10m") == nil)
    }

    @Test("CSV decode rejects non-finite numeric values and encode handles large finite numbers safely")
    func nonFiniteAndLargeNumbers() throws {
        let csv = """
        Date,Rider,Distance (mi),Elevation (ft),Elapsed Time (HH:MM)
        2026-06-01,Alex,inf,100,1:00
        2026-06-02,Alex,10,infinity,1:00
        2026-06-03,Alex,10,100,nan
        2026-06-04,Alex,20,500,1:00
        """

        let decoded = try CSVCodec.decode(csv)
        #expect(decoded.rides.count == 1)
        #expect(decoded.rides[0].distanceMiles == 20)
        #expect(decoded.issues.count == 3)

        let hugeRide = Ride(
            date: try #require(RideDate(year: 2026, month: 6, day: 5)),
            rider: "Alex",
            bike: "Road",
            distanceMiles: 1e20,
            elevationFeet: 1e20,
            elapsedMinutes: 60
        )
        let encoded = CSVCodec.encode([hugeRide])
        #expect(!encoded.isEmpty)
        #expect(encoded.contains("2026-06-05,Alex"))
    }

    @Test("Duplicate detection identifies matching existing and intra-CSV rides while keeping distinct ones")
    func duplicateDetection() throws {
        let date = try #require(RideDate(year: 2026, month: 8, day: 10))
        let existing = [
            Ride(
                date: date,
                rider: "Mike",
                environment: .outdoor,
                startLocation: "Home",
                bike: "TrekFX2",
                distanceMiles: 12.34,
                elevationFeet: 450.0,
                elapsedMinutes: 48,
                stravaURL: "https://www.strava.com/activities/123"
            )
        ]

        let matchingExistingDifferentCase = Ride(
            date: date,
            rider: "  mike ",
            environment: .outdoor,
            startLocation: "home",
            bike: "trekfx2",
            distanceMiles: 12.341,
            elevationFeet: 450.02,
            elapsedMinutes: 48,
            stravaURL: "HTTPS://WWW.STRAVA.COM/ACTIVITIES/123"
        )
        let newRide = Ride(
            date: date,
            rider: "Mike",
            environment: .outdoor,
            startLocation: "Home",
            bike: "Salsa",
            distanceMiles: 20.0,
            elevationFeet: 800,
            elapsedMinutes: 75
        )
        let intraCSVDuplicate = Ride(
            date: date,
            rider: "Mike",
            environment: .outdoor,
            startLocation: "Home",
            bike: "Salsa",
            distanceMiles: 20.0,
            elevationFeet: 800,
            elapsedMinutes: 75
        )
        let differentURLRide = Ride(
            date: date,
            rider: "Mike",
            environment: .outdoor,
            startLocation: "Home",
            bike: "TrekFX2",
            distanceMiles: 12.34,
            elevationFeet: 450.0,
            elapsedMinutes: 48,
            stravaURL: "https://www.strava.com/activities/999"
        )

        let result = CSVCodec.partitionDuplicates(
            incoming: [matchingExistingDifferentCase, newRide, intraCSVDuplicate, differentURLRide],
            existing: existing
        )
        #expect(result.duplicateCount == 2)
        #expect(result.unique.count == 2)
        #expect(result.unique[0].id == newRide.id)
        #expect(result.unique[1].id == differentURLRide.id)
    }

    @Test("Empty CSV throws CSVCodecError.emptyFile")
    func emptyCSVThrows() {
        #expect(throws: CSVCodecError.emptyFile) {
            try CSVCodec.decode("")
        }
        #expect(throws: CSVCodecError.emptyFile) {
            try CSVCodec.decode("   \n  \n")
        }
    }

    @Test("Real-world CSV headers with 2-digit years, negative validation, and Unknown defaults decode properly")
    func realWorldHeadersAndNegativeValidation() throws {
        let csv = """
        bike,rider,start,date,Elapsed Time,elevation,distance,Indoor/Outdoor
        TrekFX2,Mike,Home,3/29/25,0:34,210,6,Outdoor
        ,,,4/1/25,0:45,100,8.5,Indoor
        TrekFX2,Mike,Home,4/2/25,0:40,100,-5,Outdoor
        TrekFX2,Mike,Home,4/3/25,0:40,-10,5,Outdoor
        """

        let decoded = try CSVCodec.decode(csv)
        #expect(decoded.rides.count == 2)
        #expect(decoded.issues.count == 2)

        #expect(decoded.rides[0].date == RideDate(year: 2025, month: 3, day: 29))
        #expect(decoded.rides[0].bike == "TrekFX2")
        #expect(decoded.rides[0].rider == "Mike")
        #expect(decoded.rides[0].elapsedMinutes == 34)
        #expect(decoded.rides[0].elevationFeet == 210)
        #expect(decoded.rides[0].distanceMiles == 6)
        #expect(decoded.rides[0].environment == .outdoor)

        #expect(decoded.rides[1].date == RideDate(year: 2025, month: 4, day: 1))
        #expect(decoded.rides[1].rider == "Unknown")
        #expect(decoded.rides[1].bike == "Unknown")
        #expect(decoded.rides[1].environment == .indoor)
    }
}
