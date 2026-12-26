# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# Arguments (System V):
#   rdi = n, xmm0 = alpha, xmm1 = beta,
#   rsi = A, rdx = B, rcx = tmp (unused, reused as n4), r8 = x, r9 = y
#
# y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    leaq    (,%rdi,8), %r10         # row stride in bytes
    movq    %rdi, %rcx
    andq    $-4, %rcx               # n4 = n & ~3
    xorq    %r11, %r11              # i = 0

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # accA
    vxorpd  %ymm3, %ymm3, %ymm3     # accB
    xorq    %rax, %rax              # j = 0

.Lvec:
    cmpq    %rcx, %rax
    jge     .Lreduce
    vmovupd (%r8,%rax,8), %ymm4
    vmulpd  (%rsi,%rax,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    addq    $4, %rax
    jmp     .Lvec

.Lreduce:
    # horizontal sum of ymm2 -> xmm2[0]
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    # horizontal sum of ymm3 -> xmm3[0]
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

.Ltail:
    cmpq    %rdi, %rax
    jge     .Lstore
    vmovsd  (%r8,%rax,8), %xmm4
    vmulsd  (%rsi,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%rax,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    incq    %rax
    jmp     .Ltail

.Lstore:
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * sumA
    vmulsd  %xmm1, %xmm3, %xmm3     # beta  * sumB
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r11,8)

    addq    %r10, %rsi              # next row of A
    addq    %r10, %rdx              # next row of B
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

    vzeroupper
.Ldone:
    ret
    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
