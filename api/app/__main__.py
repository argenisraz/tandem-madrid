import os

import uvicorn

if __name__ == "__main__":
    # PORT comes from the environment (12-factor): the platform decides it, not the code.
    uvicorn.run("app.main:app", host="0.0.0.0", port=int(os.getenv("PORT", "8080")), log_config=None)
