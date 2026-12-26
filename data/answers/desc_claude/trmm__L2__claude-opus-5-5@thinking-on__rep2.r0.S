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

    leaq    (,%rdi,8), %rbx        # stride of A rows in bytes (m*8)
    leaq    (,%rsi,8), %r13        # stride of B rows in bytes (n*8)
    movq    %rsi, %r14
    andq    $-4, %r14              # n rounded down to multiple of 4
    vbroadcastsd %xmm0, %ymm1      # alpha broadcast

    xorq    %r8, %r8               # i = 0
    movq    %rcx, %r9              # Bi = B
.Li:
    cmpq    %rdi, %r8
    jge     .Ldone

    leaq    1(%r8), %r10           # k = i+1
    leaq    (%r9,%r13), %r11       # Bk = Bi + n
    movq    %r10, %rax
    imulq   %rdi, %rax
    addq    %r8, %rax
    leaq    (%rdx,%rax,8), %rax    # &A[k*m + i]
.Lk:
    cmpq    %rdi, %r10
    jge     .Lscale

    vbroadcastsd (%rax), %ymm2     # a = A[k][i]
    xorq    %r12, %r12             # j = 0
.Lj4:
    cmpq    %r14, %r12
    jge     .Ljr
    vmulpd  (%r11,%r12,8), %ymm2, %ymm3
    vaddpd  (%r9,%r12,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r9,%r12,8)
    addq    $4, %r12
    jmp     .Lj4
.Ljr:
    cmpq    %rsi, %r12
    jge     .Lknext
    vmulsd  (%r11,%r12,8), %xmm2, %xmm3
    vaddsd  (%r9,%r12,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%r12,8)
    incq    %r12
    jmp     .Ljr
.Lknext:
    incq    %r10
    addq    %r13, %r11
    addq    %rbx, %rax
    jmp     .Lk

.Lscale:
    xorq    %r12, %r12
.Ls4:
    cmpq    %r14, %r12
    jge     .Lsr
    vmulpd  (%r9,%r12,8), %ymm1, %ymm3
    vmovupd %ymm3, (%r9,%r12,8)
    addq    $4, %r12
    jmp     .Ls4
.Lsr:
    cmpq    %rsi, %r12
    jge     .Linext
    vmulsd  (%r9,%r12,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%r9,%r12,8)
    incq    %r12
    jmp     .Lsr
.Linext:
    incq    %r8
    addq    %r13, %r9
    jmp     .Li

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
