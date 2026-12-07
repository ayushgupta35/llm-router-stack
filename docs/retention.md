# Data retention

LiteLLM is configured with a 90-day raw spend-log retention period and a daily
cleanup interval:

```yaml
maximum_spend_logs_retention_period: "90d"
maximum_spend_logs_retention_interval: "1d"
```

The cleanup targets the exact per-request rows in `LiteLLM_SpendLogs` and
`SpendLogDelivery`. Those rows contain request-level detail such as timestamps,
model/deployment information, token counts, and spend metadata, so the exact
request history expires after 90 days.

Daily aggregate token, request, and spend tables are not pruned by this policy.
They remain available for year-long usage queries and trend views. This is a
deliberate tradeoff: long-term totals are retained while exact per-request
details are bounded.

The local Ollama model files, prompt caches, and PostgreSQL data directory are
not copied into this repository. They are runtime state managed outside git.
