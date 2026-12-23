import csv
import statistics
import json

with open("input.csv", encoding="utf-8-sig", newline="") as stream:
    scores = [int(item["score"]) for item in csv.DictReader(stream)]
average = statistics.mean(scores)
percent = round(100 * sum(score >= 60 for score in scores) / len(scores), 2)
if percent.is_integer():
    percent = int(percent)
print("平均值", average, "及格率", str(percent) + "%")
with open("summary.csv", "w", newline="") as stream:
    csv.writer(stream).writerows([["mean", "pass_percent"], [average, percent]])
rows = [["0-59", sum(x < 60 for x in scores)], ["60-79", sum(60 <= x < 80 for x in scores)],
        ["80-100", sum(x >= 80 for x in scores)]]
with open("groups.csv", "w", newline="") as stream:
    csv.writer(stream).writerows([["group", "count"]] + rows)
print("PT1 " + json.dumps({"columns": ["分数段", "人数"], "rows": rows, "bar": True}))
