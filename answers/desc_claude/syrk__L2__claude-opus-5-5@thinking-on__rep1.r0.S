# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbx
    pushq   %r12

    leaq    0(,%rsi,8), %rbx        # row stride of A in bytes (m*8)
    xorq    %r8, %r8                # i = 0
    movq    %rcx, %r10              # Ai = &A[0]
    movq    %rdx, %r12              # Ci = &C[0]
    movq    %rsi, %rdx
    andq    $-4, %rdx               # m4 = m & ~3

.Li:
    xorq    %r9, %r9                # j = 0
    movq    %rcx, %r11              # Aj = &A[0]
.Lj:
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rax, %rax              # k = 0
.Lk4:
    cmpq    %rdx, %rax
    jge     .Lreduce
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  (%r11,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Lk4
.Lreduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
.Ltail:
    cmpq    %rsi, %rax
    jge     .Ldone
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  (%r11,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Ltail
.Ldone:
    vmulsd  %xmm0, %xmm2, %xmm2             # alpha * dot
    vmulsd  (%r12,%r9,8), %xmm1, %xmm3      # beta * C[i,j]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%r9,8)

    addq    %rbx, %r11              # Aj += m
    incq    %r9
    cmpq    %r8, %r9
    jle     .Lj

    addq    %rbx, %r10              # Ai += m
    leaq    (%r12,%rdi,8), %r12     # Ci += n
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Li

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
