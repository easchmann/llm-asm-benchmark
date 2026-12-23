# gesummv: y = alpha * (A * x) + beta * (B * x), tmp used as scratch for A*x
#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# SysV x86-64 argument mapping:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y

    .text
    .globl gesummv
    .type gesummv,@function
gesummv:
    testq   %rdi, %rdi
    jle     .Lret

    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r10      # n
    xorq    %r11, %r11      # i = 0

.Louter:
    cmpq    %r10, %r11
    jge     .Ldone

    movq    %r11, %rax
    imulq   %r10, %rax      # i*n
    leaq    (%rsi,%rax,8), %r12   # &A[i*n]
    leaq    (%rdx,%rax,8), %r13   # &B[i*n]

    xorpd   %xmm2, %xmm2    # sumA accumulator
    xorpd   %xmm3, %xmm3    # sumB accumulator
    xorq    %r14, %r14      # j = 0

.Linner:
    cmpq    %r10, %r14
    jge     .Linner_done

    movsd   (%r12,%r14,8), %xmm4
    mulsd   (%r8,%r14,8), %xmm4
    addsd   %xmm4, %xmm2

    movsd   (%r13,%r14,8), %xmm5
    mulsd   (%r8,%r14,8), %xmm5
    addsd   %xmm5, %xmm3

    incq    %r14
    jmp     .Linner

.Linner_done:
    movsd   %xmm2, (%rcx,%r11,8)   # tmp[i] = sumA

    movsd   %xmm0, %xmm6
    mulsd   %xmm2, %xmm6           # alpha * sumA
    movsd   %xmm1, %xmm7
    mulsd   %xmm3, %xmm7           # beta * sumB
    addsd   %xmm7, %xmm6
    movsd   %xmm6, (%r9,%r11,8)    # y[i] = alpha*sumA + beta*sumB

    incq    %r11
    jmp     .Louter

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12

.Lret:
    ret
    .size gesummv, .-gesummv
