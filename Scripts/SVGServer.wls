#!/usr/bin/env wolframscript

Get[FileNameJoin[{DirectoryName[$InputFileName, 2], "Kernel", "CSockets.wl"}]];
Get[FileNameJoin[{DirectoryName[$InputFileName], "TCPProfiles.wl"}]];


svgBody = StringToByteArray["<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 480 240'><title>CSockets</title><rect width='480' height='240' rx='20' fill='#142330'/><path d='M24 120h84l24-28 28 78 34-126 33 150 28-74h201' fill='none' stroke='#58dfb1' stroke-width='6' stroke-linejoin='round'/><text x='24' y='214' font-family='monospace' font-size='21' fill='white'>CSockets</text></svg>"];
svgHeaders = StringToByteArray["HTTP/1.1 200 OK\r\nContent-Type: image/svg+xml\r\nContent-Length: " <> IntegerString[Length[svgBody]] <> "\r\nCache-Control: no-store\r\n\r\n"];
svgResponse = Join[svgHeaders, svgBody];
badRequest = StringToByteArray["HTTP/1.1 400 Bad Request\r\nConnection: close\r\nContent-Length: 0\r\n\r\n"];
pending = <||>;


serveSVG[event_Association] :=
Module[{socket = event["SourceSocket"], request, end, header, response, close},
    request = Lookup[pending, socket, ""] <> ByteArrayToString[event["DataByteArray"], "ISO8859-1"];
    KeyDropFrom[pending, socket];
    While[request =!= "",
        end = StringPosition[request, "\r\n\r\n", 1];
        If[(end === {} && StringLength[request] > 16384) || (end =!= {} && end[[1, 2]] > 16384),
            BinaryWrite[socket, badRequest]; Close[socket]; Return[Null]
        ];
        If[end === {}, pending[socket] = request; Return[Null]];
        header = StringTake[request, end[[1, 2]]];
        request = StringDrop[request, end[[1, 2]]];
        response = Which[
            StringStartsQ[header, "GET "], svgResponse,
            StringStartsQ[header, "HEAD "], svgHeaders,
            True, badRequest
        ];
        close = response === badRequest || StringContainsQ[header, " HTTP/1.0\r\n"] ||
            StringContainsQ[header, RegularExpression["(?im)^Connection:[ \\t]*close[ \\t]*\\r$"]];
        If[!close && request === "", Return[response]];
        BinaryWrite[socket, response];
        If[close, Close[socket]; Return[Null]]
    ];
    Null
];


server = CSocketOpen["tcp://127.0.0.1:8080"];
If[!MatchQ[server, _CSocketObject], Print[server]; Exit[1]];
server["Handler"] = CSocketHandler[
    "Accepted" -> (CSocketTCPConfigure[#AcceptedSocket, "Latency"]&),
    "Received" -> serveSVG,
    "Closed" -> (KeyDropFrom[pending, #ClosedSocket]&),
    "Error" -> (KeyDropFrom[pending, #ErrorSocket]&)
];
Print["Serving SVG at http://127.0.0.1:8080/"];
CheckAbort[
    While[True,
        events = CSocketHandle[];
        If[FailureQ[events], Print[events]; Break[]];
        If[events === {}, SocketWaitNext[CSocketObject /@ Keys[$CSockets], "Timeout" -> 1]]
    ],
    Null
];
Scan[Close, CSocketObject /@ Keys[$CSockets]];
