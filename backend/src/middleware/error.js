import { ZodError } from 'zod';

export class ApiError extends Error {
  constructor(statusCode, message, details) {
    super(message);
    this.statusCode = statusCode;
    this.details = details;
  }
}

export function notFoundHandler(req, res, next) {
  next(new ApiError(404, `Route nicht gefunden: ${req.method} ${req.path}`));
}

export function errorHandler(error, req, res, next) {
  if (res.headersSent) {
    next(error);
    return;
  }

  const isValidationError = error instanceof ZodError;
  const statusCode = isValidationError ? 400 : error.statusCode ?? 500;
  const payload = {
    error: {
      message:
        statusCode === 500
          ? 'Interner Serverfehler.'
          : isValidationError
            ? validationMessage(error)
            : error.message,
    },
  };

  if (isValidationError) {
    payload.error.details = error.issues.map((issue) => ({
      field: issue.path.join('.'),
      message: issue.message,
    }));
  } else if (error.details) {
    payload.error.details = error.details;
  }

  if (statusCode === 500) {
    console.error(error);
  }

  res.status(statusCode).json(payload);
}

function validationMessage(error) {
  return error.issues[0]?.message ?? 'Ungueltige Eingabe.';
}
