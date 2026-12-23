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
# Implementation notes (AT&T syntax as required by GNU as):
#  - Accumulators live in xmm2 (tmp[i]) and xmm3 (y[i]); since the arrays do
#    not overlap, the "store zero / read back" accesses are kept in registers.
#    tmp[i] is still stored at the end of each row to mirror the reference.
#  - mulsd/addsd are used so the FP rounding matches the scalar C reference
#    exactly (no fused-multiply-add, no reordering of the accumulation).
#  - Memory operands use the AT&T form disp(base,index,scale):
#        A[i*n + j] -> (%rsi,%rax,8), x[j] -> (%r8,%rax,8), etc.

    .text
    .globl  gesummv
    .type   gesummv, @function

gesummv:
    xorl    %r10d, %r10d            # i = 0

.Lrow_loop:
    cmpq    %rdi, %r10              # i < n ?
    jge     .Ldone

    movq    %r10, %r11
    shlq    $3, %r11                # r11 = i * 8 (byte offset into tmp/y)

    xorps   %xmm2, %xmm2            # tmp[i] = 0.0
    xorps   %xmm3, %xmm3            # y[i]   = 0.0

    xorl    %eax, %eax              # j = 0

.Lcol_loop:
    cmpq    %rdi, %rax              # j < n ?
    jge     .Lrow_end

    # tmp[i] += A[i*n + j] * x[j]
    movsd   (%rsi,%rax,8), %xmm4    # A[i*n + j]
    mulsd   (%r8,%rax,8), %xmm4     #   * x[j]
    addsd   %xmm4, %xmm2            #   + tmp[i]

    # y[i] += B[i*n + j] * x[j]
    movsd   (%rdx,%rax,8), %xmm5    # B[i*n + j]
    mulsd   (%r8,%rax,8), %xmm5     #   * x[j]
    addsd   %xmm5, %xmm3            #   + y[i]

    incq    %rax                    # j++
    jmp     .Lcol_loop

.Lrow_end:
    # tmp[i] = accumulated tmp value (final tmp contents unchecked,
    #          but stored to mirror the reference semantics)
    movsd   %xmm2, (%rcx,%r11,8)    # tmp[i]

    # y[i] = alpha * tmp[i] + beta * y[i]
    mulsd   %xmm0, %xmm2            # alpha * tmp[i]
    mulsd   %xmm1, %xmm3            # beta  * y_acc
    addsd   %xmm3, %xmm2            # sum
    movsd   %xmm2, (%r9,%r11,8)     # y[i]

    # advance A and B row pointers by one row (n * 8 bytes)
    movq    %rdi, %rax
    shlq    $3, %rax                # n * 8
    addq    %rax, %rsi
    addq    %rax, %rdx

    incq    %r10                    # i++
    jmp     .Lrow_loop

.Ldone:
    ret

    .size   gesummv, . - gesummv
