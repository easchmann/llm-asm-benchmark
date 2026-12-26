    .text
    .globl syrk
    .type syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    leaq    0(,%rsi,8), %rbx        # row stride of A in bytes (m*8)
    leaq    0(,%rdi,8), %r14        # row stride of C in bytes (n*8)
    movq    %rsi, %r13
    andq    $-4, %r13               # vector part of m

    xorq    %r8, %r8                # i = 0
    movq    %rcx, %r10              # r10 = &A[i][0]
    movq    %rdx, %r12              # r12 = &C[i][0]
.Li:
    cmpq    %rdi, %r8
    jge     .Ldone

    xorq    %r9, %r9                # j = 0
    movq    %rcx, %r11              # r11 = &A[j][0]
.Lj:
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rax, %rax
    cmpq    %r13, %rax
    jge     .Lvec_done
.Lvec:
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  (%r11,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    cmpq    %r13, %rax
    jl      .Lvec
.Lvec_done:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    cmpq    %rsi, %rax
    jge     .Ltail_done
.Ltail:
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  (%r11,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Ltail
.Ltail_done:
    vmulsd  %xmm0, %xmm2, %xmm2             # alpha * sum
    vmulsd  (%r12,%r9,8), %xmm1, %xmm3      # beta * C[i][j]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%r9,8)

    addq    %rbx, %r11
    incq    %r9
    cmpq    %r8, %r9
    jle     .Lj

    addq    %rbx, %r10
    addq    %r14, %r12
    incq    %r8
    jmp     .Li

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
