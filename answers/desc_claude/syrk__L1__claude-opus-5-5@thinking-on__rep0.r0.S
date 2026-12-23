# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        leaq    0(,%rsi,8), %r11        # row stride of A in bytes (m*8)
        leaq    0(,%rdi,8), %rbx        # row stride of C in bytes (n*8)
        movq    %rsi, %r15
        andq    $-4, %r15               # m rounded down to multiple of 4

        xorq    %r8, %r8                # i = 0
        movq    %rcx, %r9               # r9 = &A[i][0]
        movq    %rdx, %r10              # r10 = &C[i][0]
.Li:
        xorq    %r12, %r12              # j = 0
        movq    %rcx, %r13              # r13 = &A[j][0]
.Lj:
        vxorpd  %ymm2, %ymm2, %ymm2
        xorq    %r14, %r14              # k = 0
.Lk4:
        cmpq    %r15, %r14
        jge     .Lk4done
        vmovupd (%r9,%r14,8), %ymm3
        vmovupd (%r13,%r14,8), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $4, %r14
        jmp     .Lk4
.Lk4done:
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2     # low lane = vector partial sum
.Lk1:
        cmpq    %rsi, %r14
        jge     .Lkdone
        vmovsd  (%r9,%r14,8), %xmm3
        vmulsd  (%r13,%r14,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        incq    %r14
        jmp     .Lk1
.Lkdone:
        vmulsd  %xmm0, %xmm2, %xmm2             # alpha * sum
        vmulsd  (%r10,%r12,8), %xmm1, %xmm3     # beta * C[i][j]
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r10,%r12,8)

        addq    %r11, %r13
        incq    %r12
        cmpq    %r8, %r12
        jle     .Lj

        addq    %r11, %r9
        addq    %rbx, %r10
        incq    %r8
        cmpq    %rdi, %r8
        jl      .Li

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
