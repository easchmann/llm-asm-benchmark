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

    vbroadcastsd %xmm0, %ymm0          # ymm0 = alpha x4 (low lane = alpha)
    leaq    (,%rsi,8), %r12            # row stride of B in bytes
    leaq    (,%rdi,8), %r13            # row stride of A in bytes
    movq    %rsi, %r14
    andq    $-4, %r14                  # n rounded down to multiple of 4

    xorq    %r8, %r8                   # i = 0
    movq    %rcx, %r9                  # r9 = &B[i][0]
.Li_loop:
    leaq    1(%r8), %r10               # k = i + 1
    movq    %r9, %r11
    addq    %r12, %r11                 # r11 = &B[k][0]
    movq    %r10, %rax
    imulq   %r13, %rax                 # k*m*8
    addq    %rdx, %rax
    leaq    (%rax,%r8,8), %rax         # rax = &A[k][i]

.Lk_loop:
    cmpq    %rdi, %r10
    jge     .Lscale
    vbroadcastsd (%rax), %ymm1         # a = A[k][i]
    xorq    %rbx, %rbx                 # j = 0
.Lj4:
    cmpq    %r14, %rbx
    jge     .Ljt
    vmulpd  (%r11,%rbx,8), %ymm1, %ymm2
    vaddpd  (%r9,%rbx,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rbx,8)
    addq    $4, %rbx
    jmp     .Lj4
.Ljt:
    cmpq    %rsi, %rbx
    jge     .Lknext
    vmulsd  (%r11,%rbx,8), %xmm1, %xmm2
    vaddsd  (%r9,%rbx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rbx,8)
    incq    %rbx
    jmp     .Ljt
.Lknext:
    incq    %r10
    addq    %r12, %r11
    addq    %r13, %rax
    jmp     .Lk_loop

.Lscale:
    xorq    %rbx, %rbx
.Ls4:
    cmpq    %r14, %rbx
    jge     .Lst
    vmulpd  (%r9,%rbx,8), %ymm0, %ymm2
    vmovupd %ymm2, (%r9,%rbx,8)
    addq    $4, %rbx
    jmp     .Ls4
.Lst:
    cmpq    %rsi, %rbx
    jge     .Linext
    vmulsd  (%r9,%rbx,8), %xmm0, %xmm2
    vmovsd  %xmm2, (%r9,%rbx,8)
    incq    %rbx
    jmp     .Lst
.Linext:
    incq    %r8
    addq    %r12, %r9
    cmpq    %rdi, %r8
    jl      .Li_loop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
