# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# For each i, and each j <= i:
#   C[i][j] = beta*C[i][j] + alpha * dot(A[i,:], A[j,:])
#
# Arguments (System V):
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %r12

        movq    %rsi, %rbx
        andq    $-4, %rbx               # rbx = m rounded down to a multiple of 4

        xorq    %r8, %r8                # i = 0
        movq    %rcx, %r10              # r10 = &A[i][0]
        movq    %rdx, %r12              # r12 = &C[i][0]
.Li:
        xorq    %r9, %r9                # j = 0
        movq    %rcx, %r11              # r11 = &A[j][0]
.Lj:
        vxorpd  %ymm2, %ymm2, %ymm2     # accumulator
        xorq    %rax, %rax              # k = 0
.Lk4:
        cmpq    %rbx, %rax
        jge     .Lreduce
        vmovupd (%r10,%rax,8), %ymm3
        vmulpd  (%r11,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $4, %rax
        jmp     .Lk4
.Lreduce:
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2     # low lane = full sum
.Lk1:
        cmpq    %rsi, %rax
        jge     .Lstore
        vmovsd  (%r10,%rax,8), %xmm3
        vmulsd  (%r11,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        incq    %rax
        jmp     .Lk1
.Lstore:
        vmulsd  %xmm0, %xmm2, %xmm2     # alpha * dot
        vmovsd  (%r12,%r9,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3     # beta * C[i][j]
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r12,%r9,8)

        incq    %r9
        leaq    (%r11,%rsi,8), %r11     # next row j of A
        cmpq    %r8, %r9
        jle     .Lj

        incq    %r8
        leaq    (%r10,%rsi,8), %r10     # next row i of A
        leaq    (%r12,%rdi,8), %r12     # next row i of C
        cmpq    %rdi, %r8
        jl      .Li

        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
