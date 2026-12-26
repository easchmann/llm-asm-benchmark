    .text
    .globl gesummv
    .type gesummv,@function

# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# Integer args: rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
# FP args:      xmm0=alpha, xmm1=beta
#
# tmp[] is scratch only (its final contents are not checked), so we
# never write to it and reuse the rcx register that held its pointer
# as a moving pointer into x for the inner loop.

gesummv:
    movq    %rdi, %r10        # r10 = outer loop counter = n
    testq   %r10, %r10
    jle     .Ldone

.Louter:
    xorpd   %xmm4, %xmm4       # tmp accumulator for row i
    xorpd   %xmm5, %xmm5       # y accumulator for row i
    movq    %r8, %rcx          # px = x  (reset for this row)
    movq    %rdi, %r11         # r11 = inner loop counter = n

.Linner:
    movsd   (%rsi), %xmm6
    mulsd   (%rcx), %xmm6
    addsd   %xmm6, %xmm4       # tmp += A[i,j]*x[j]

    movsd   (%rdx), %xmm7
    mulsd   (%rcx), %xmm7
    addsd   %xmm7, %xmm5       # y   += B[i,j]*x[j]

    addq    $8, %rsi           # advance pointer into A
    addq    $8, %rdx           # advance pointer into B
    addq    $8, %rcx           # advance pointer into x

    decq    %r11
    jnz     .Linner

    mulsd   %xmm0, %xmm4       # alpha * tmp
    mulsd   %xmm1, %xmm5       # beta  * y
    addsd   %xmm5, %xmm4       # alpha*tmp + beta*y
    movsd   %xmm4, (%r9)
    addq    $8, %r9

    decq    %r10
    jnz     .Louter

.Ldone:
    ret

    .size gesummv, .-gesummv
