    .text
    .globl trmm
    .type trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    vbroadcastsd %xmm0, %ymm3          # alpha broadcast
    leaq    0(,%rsi,8), %rbx           # rbx = n*8 (row stride of B)
    leaq    0(,%rdi,8), %r12           # r12 = m*8 (row stride of A)

    xorq    %r8, %r8                   # i = 0
.Li:
    leaq    1(%r8), %r10               # k = i+1
    leaq    (%rcx,%rbx), %r11          # rowk = rowi + n
    movq    %r10, %r9
    imulq   %r12, %r9                  # (i+1)*m*8
    addq    %rdx, %r9
    leaq    (%r9,%r8,8), %r9           # &A[(i+1)*m + i]

.Lk:
    cmpq    %rdi, %r10
    jge     .Lscale

    vbroadcastsd (%r9), %ymm1          # a = A[k*m+i]
    xorq    %rax, %rax                 # j = 0
.Lv:
    leaq    4(%rax), %r13
    cmpq    %rsi, %r13
    jg      .Lt
    vmovupd (%r11,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rcx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)
    movq    %r13, %rax
    jmp     .Lv
.Lt:
    cmpq    %rsi, %rax
    jge     .Lknext
    vmovsd  (%r11,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rcx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lt
.Lknext:
    incq    %r10
    addq    %rbx, %r11
    addq    %r12, %r9
    jmp     .Lk

.Lscale:
    xorq    %rax, %rax
.Lsv:
    leaq    4(%rax), %r13
    cmpq    %rsi, %r13
    jg      .Lst
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)
    movq    %r13, %rax
    jmp     .Lsv
.Lst:
    cmpq    %rsi, %rax
    jge     .Linext
    vmulsd  (%rcx,%rax,8), %xmm3, %xmm2
    vmovsd  %xmm2, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lst

.Linext:
    addq    %rbx, %rcx                 # rowi += n
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Li

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
