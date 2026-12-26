.text
.globl gesummv
.type gesummv,@function
# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# Args (SysV):
# rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
# rcx = tmp, r8 = x, r9 = y
gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx

    movsd   %xmm0, %xmm14       # keep alpha safe across inner loop
    movsd   %xmm1, %xmm15       # keep beta safe across inner loop

    xorq    %r10, %r10          # i = 0

.Lrow_loop:
    xorpd   %xmm2, %xmm2        # sum_a = 0
    xorpd   %xmm3, %xmm3        # sum_b = 0

    movq    %r10, %rax
    imulq   %rdi, %rax          # rax = i*n
    leaq    (%rsi,%rax,8), %r11 # r11 = &A[i*n]
    leaq    (%rdx,%rax,8), %rbx # rbx = &B[i*n]

    xorq    %rax, %rax          # j = 0

.Linner:
    cmpq    %rdi, %rax
    jge     .Linner_done
    movsd   (%r11,%rax,8), %xmm4   # A[i,j]
    movsd   (%rbx,%rax,8), %xmm5   # B[i,j]
    movsd   (%r8,%rax,8), %xmm6    # x[j]
    mulsd   %xmm6, %xmm4
    addsd   %xmm4, %xmm2
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm3
    incq    %rax
    jmp     .Linner

.Linner_done:
    movsd   %xmm2, (%rcx,%r10,8)   # tmp[i] = sum_a

    movsd   %xmm2, %xmm7
    mulsd   %xmm14, %xmm7          # alpha * sum_a
    movsd   %xmm3, %xmm8
    mulsd   %xmm15, %xmm8          # beta * sum_b
    addsd   %xmm8, %xmm7
    movsd   %xmm7, (%r9,%r10,8)    # y[i] = alpha*sum_a + beta*sum_b

    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow_loop

    popq    %rbx
.Ldone:
    ret
.size gesummv, .-gesummv
