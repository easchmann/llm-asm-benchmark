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

    leaq    (,%rsi,8), %r12          # r12 = n*8 (row stride of B)
    leaq    (,%rdi,8), %r13          # r13 = m*8 (row stride of A)
    movq    %rsi, %r14
    andq    $-4, %r14                # r14 = n rounded down to multiple of 4
    vbroadcastsd %xmm0, %ymm1        # ymm1 = alpha x4

    xorq    %r8, %r8                 # i = 0
    movq    %rcx, %r11               # r11 = &B[i][0]
.Li:
    leaq    1(%r8), %r9              # k = i+1
    movq    %r11, %rax
    addq    %r12, %rax               # rax = &B[k][0]
    movq    %r9, %rbx
    imulq   %r13, %rbx
    leaq    (%rdx,%rbx), %rbx
    leaq    (%rbx,%r8,8), %rbx       # rbx = &A[k][i]
.Lk:
    cmpq    %rdi, %r9
    jge     .Lscale
    vbroadcastsd (%rbx), %ymm2       # a = A[k][i]
    xorq    %r10, %r10               # j = 0
.Lj4:
    cmpq    %r14, %r10
    jge     .Ljt
    vmulpd  (%rax,%r10,8), %ymm2, %ymm3
    vaddpd  (%r11,%r10,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%r10,8)
    addq    $4, %r10
    jmp     .Lj4
.Ljt:
    cmpq    %rsi, %r10
    jge     .Lknext
    vmulsd  (%rax,%r10,8), %xmm2, %xmm3
    vaddsd  (%r11,%r10,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%r10,8)
    incq    %r10
    jmp     .Ljt
.Lknext:
    incq    %r9
    addq    %r12, %rax
    addq    %r13, %rbx
    jmp     .Lk

.Lscale:
    xorq    %r10, %r10
.Ls4:
    cmpq    %r14, %r10
    jge     .Lst
    vmulpd  (%r11,%r10,8), %ymm1, %ymm3
    vmovupd %ymm3, (%r11,%r10,8)
    addq    $4, %r10
    jmp     .Ls4
.Lst:
    cmpq    %rsi, %r10
    jge     .Linext
    vmulsd  (%r11,%r10,8), %xmm0, %xmm3
    vmovsd  %xmm3, (%r11,%r10,8)
    incq    %r10
    jmp     .Lst
.Linext:
    incq    %r8
    addq    %r12, %r11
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
