    .text
    .globl trmm
    .type trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    vbroadcastsd %xmm0, %ymm0          # alpha broadcast
    leaq    (,%rsi,8), %rbx            # row stride of B in bytes
    leaq    (,%rdi,8), %r12            # row stride of A in bytes
    movq    %rsi, %r14
    andq    $-4, %r14                  # n rounded down to multiple of 4

    xorq    %r8, %r8                   # i = 0
    movq    %rcx, %r10                 # r10 = &B[i][0]
.Li:
    leaq    1(%r8), %r9                # k = i+1
    movq    %r10, %r11
    addq    %rbx, %r11                 # r11 = &B[k][0]
    movq    %r9, %r13
    imulq   %r12, %r13                 # (i+1)*m*8
    leaq    (%r13,%r8,8), %r13
    addq    %rdx, %r13                 # r13 = &A[k][i]
.Lk:
    cmpq    %rdi, %r9
    jge     .Lscale
    vbroadcastsd (%r13), %ymm1         # a = A[k][i]
    xorl    %eax, %eax                 # j = 0
.Lj4:
    cmpq    %r14, %rax
    jge     .Lj1
    vmulpd  (%r11,%rax,8), %ymm1, %ymm2
    vaddpd  (%r10,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rax,8)
    addq    $4, %rax
    jmp     .Lj4
.Lj1:
    cmpq    %rsi, %rax
    jge     .Lknext
    vmulsd  (%r11,%rax,8), %xmm1, %xmm2
    vaddsd  (%r10,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%rax,8)
    incq    %rax
    jmp     .Lj1
.Lknext:
    incq    %r9
    addq    %rbx, %r11
    addq    %r12, %r13
    jmp     .Lk

.Lscale:
    xorl    %eax, %eax
.Ls4:
    cmpq    %r14, %rax
    jge     .Ls1
    vmulpd  (%r10,%rax,8), %ymm0, %ymm2
    vmovupd %ymm2, (%r10,%rax,8)
    addq    $4, %rax
    jmp     .Ls4
.Ls1:
    cmpq    %rsi, %rax
    jge     .Linext
    vmulsd  (%r10,%rax,8), %xmm0, %xmm2
    vmovsd  %xmm2, (%r10,%rax,8)
    incq    %rax
    jmp     .Ls1
.Linext:
    incq    %r8
    addq    %rbx, %r10
    cmpq    %rdi, %r8
    jl      .Li

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
