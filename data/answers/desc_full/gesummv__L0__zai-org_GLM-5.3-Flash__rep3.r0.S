# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# for (long i = 0; i < n; i++) {
#     tmp[i] = 0.0;
#     y[i]   = 0.0;
#     for (long j = 0; j < n; j++) {
#         tmp[i] = A[i*n + j] * x[j] + tmp[i];
#         y[i]   = B[i*n + j] * x[j] + y[i];
#     }
#     y[i] = alpha * tmp[i] + beta * y[i];
# }
#
# System V AMD64 argument mapping:
#   rdi = n, xmm0 = alpha, xmm1 = beta,
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# Implementation notes:
#  - Accumulators live in xmm2 (tmp[i]) and xmm3 (y[i]); the arrays do not
#    overlap, so the intermediate "store zero / read back" accesses can be
#    kept in registers. tmp[i] is stored at the end of each row anyway.
#  - mulsd/addsd are used so the FP rounding matches the scalar C reference
#    exactly (no fused-multiply-add, no reordering of the accumulation).
#  - rsi / rdx are advanced by n*8 bytes after each row, so no callee-saved
#    registers are required.
#  - Only xmm registers already holding arguments plus caller-saved scratch
#    registers are used; no function calls are made.

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    xor     r10d, r10d               # i = 0

.Lrow_loop:
    cmp     r10, rdi                 # i < n ?
    jge     .Ldone

    mov     r11, r10
    shl     r11, 3                   # r11 = i * 8 (byte offset into tmp/y)

    xorps   xmm2, xmm2               # tmp[i] = 0.0
    xorps   xmm3, xmm3               # y[i]   = 0.0

    xor     eax, eax                 # j = 0

.Lcol_loop:
    cmp     rax, rdi                 # j < n ?
    jge     .Lrow_end

    # tmp[i] += A[i*n + j] * x[j]
    movsd   xmm4, [rsi + rax*8]      # A[i*n + j]
    mulsd   xmm4, [r8 + rax*8]       #   * x[j]
    addsd   xmm2, xmm4               #   + tmp[i]

    # y[i] += B[i*n + j] * x[j]
    movsd   xmm5, [rdx + rax*8]      # B[i*n + j]
    mulsd   xmm5, [r8 + rax*8]       #   * x[j]
    addsd   xmm3, xmm5               #   + y[i]

    inc     rax                      # j++
    jmp     .Lcol_loop

.Lrow_end:
    # tmp[i] = accumulated tmp value (final tmp contents unchecked,
    #          but stored to mirror the reference semantics)
    movsd   [rcx + r11], xmm2        # tmp[i]

    # y[i] = alpha * tmp[i] + beta * y[i]
    mulsd   xmm2, xmm0               # alpha * tmp[i]
    mulsd   xmm3, xmm1               # beta  * y_acc
    addsd   xmm2, xmm3               # sum
    movsd   [r9 + r11], xmm2         # y[i]

    # advance A and B row pointers by one row (n * 8 bytes)
    mov     rax, rdi
    shl     rax, 3                   # n * 8
    add     rsi, rax
    add     rdx, rax

    inc     r10                      # i++
    jmp     .Lrow_loop

.Ldone:
    ret

    .size gesummv, . - gesummv
