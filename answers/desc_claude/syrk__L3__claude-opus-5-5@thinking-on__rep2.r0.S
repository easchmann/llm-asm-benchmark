# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# For i in [0,n), j in [0,i]:
#   C[i*n+j] = beta*C[i*n+j] + alpha * sum_k A[i*m+k]*A[j*m+k]

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbx
    pushq   %r12

    movq    %rsi, %rbx
    andq    $-4, %rbx               # rbx = m rounded down to multiple of 4

    xorl    %r8d, %r8d              # i = 0
    movq    %rcx, %r10              # r10 = &A[i*m]
    movq    %rdx, %r12              # r12 = &C[i*n]

.Li:
    xorl    %r9d, %r9d              # j = 0
    movq    %rcx, %r11              # r11 = &A[j*m]

.Lj:
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator
    xorl    %eax, %eax              # k = 0
    jmp     .Lk4check
.Lk4:
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  (%r11,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
.Lk4check:
    cmpq    %rbx, %rax
    jb      .Lk4

    # horizontal reduction of ymm2 into xmm2[0]
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Lk1:
    cmpq    %rsi, %rax
    jae     .Lkdone
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  (%r11,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Lk1

.Lkdone:
    vmulsd  %xmm0, %xmm2, %xmm2             # alpha * dot
    vmulsd  (%r12,%r9,8), %xmm1, %xmm3      # beta * C[i][j]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%r9,8)

    leaq    (%r11,%rsi,8), %r11     # next row j of A
    incq    %r9
    cmpq    %r8, %r9
    jbe     .Lj                     # while j <= i

    leaq    (%r10,%rsi,8), %r10     # next row i of A
    leaq    (%r12,%rdi,8), %r12     # next row i of C
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Li                     # while i < n

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
