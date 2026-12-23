    .text
    .globl trmm
    .type trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
trmm:
    pushq   %rbx
    pushq   %r12

    vbroadcastsd %xmm0, %ymm15          # alpha broadcast (xmm15 low = alpha)
    leaq    (,%rsi,8), %rbx             # row stride of B in bytes
    movq    %rsi, %r12
    andq    $-4, %r12                   # n rounded down to multiple of 4

    xorq    %r8, %r8                    # i = 0
.Li:
    leaq    1(%r8), %r9                 # k = i + 1
    leaq    (%rcx,%rbx), %r10           # Bk = Bi + stride
    movq    %r9, %r11
    imulq   %rdi, %r11
    addq    %r8, %r11
    leaq    (%rdx,%r11,8), %r11         # &A[k*m + i]

.Lk:
    cmpq    %rdi, %r9
    jge     .Lscale
    vbroadcastsd (%r11), %ymm1          # a = A[k][i]
    xorl    %eax, %eax                  # j = 0
.Lj4:
    cmpq    %r12, %rax
    jge     .Ljt
    vmovupd (%r10,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rcx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lj4
.Ljt:
    cmpq    %rsi, %rax
    jge     .Lknext
    vmovsd  (%r10,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rcx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%rax,8)
    incq    %rax
    jmp     .Ljt
.Lknext:
    incq    %r9
    addq    %rbx, %r10
    leaq    (%r11,%rdi,8), %r11
    jmp     .Lk

.Lscale:
    xorl    %eax, %eax
.Ls4:
    cmpq    %r12, %rax
    jge     .Lst
    vmovupd (%rcx,%rax,8), %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Ls4
.Lst:
    cmpq    %rsi, %rax
    jge     .Linext
    vmovsd  (%rcx,%rax,8), %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lst

.Linext:
    incq    %r8
    addq    %rbx, %rcx
    cmpq    %rdi, %r8
    jl      .Li

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
