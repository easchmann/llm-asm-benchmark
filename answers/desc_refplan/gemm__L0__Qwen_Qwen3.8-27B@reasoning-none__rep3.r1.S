    .globl gemm
    .text
    .p2align 4

gemm:
    # rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B, xmm0=alpha, xmm1=beta
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk

    movq    %r13, %rbx
    andq    $-4, %rbx       # rbx = nj & ~3 (number of vector columns)

    vbroadcastsd  %xmm1, %ymm5  # ymm5 = beta broadcast

    # r15 = row index i
    xorl    %r15d, %r15d

.Li:
    cmpq    %r12, %r15
    jge     .Lend

    # rbp = C + i*nj
    movq    %r15, %rax
    imulq   %r13, %rax
    leaq    (%rcx,%rax,8), %rbp

    # r10 = A + i*nk
    movq    %r15, %rax
    imulq   %r14, %rax
    leaq    (%r8,%rax,8), %r10

    # Scale C row: C[j] *= beta
    movq    %rbx, %rax
.Lsv:
    testq   %rax, %rax
    jle     .Lss
    vmulpd  (%rbp,%rax), %ymm5, %ymm2
    vmovapd %ymm2, (%rbp,%rax)
    addq    $32, %rax
    jmp     .Lsv
.Lss:
    movq    %rbx, %rax
.Lssl:
    cmpq    %r13, %rax
    jge     .Lsd
    vmulpd  (%rbp,%rax,8), %xmm1, %xmm2
    vmovsd  %xmm2, (%rbp,%rax,8)
    addq    $1, %rax
    jmp     .Lssl
.Lsd:

    # k loop
    xorl    %eax, %eax
.Lk:
    cmpq    %r14, %rax
    jge     .Lkd

    # s = alpha * A[i][k]
    vmulsd  (%r10,%rax,8), %xmm0, %xmm2
    vbroadcastsd  %xmm2, %ymm2

    # r11 = B + k*nj
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    (%r9,%rcx,8), %r11

    # Vector part: C[j..j+3] += s * B[k][j..j+3]
    movq    %rbx, %rcx
.Lkv:
    testq   %rcx, %rcx
    jle     .Lks
    vmulpd  (%r11,%rcx), %ymm2, %ymm3
    vaddpd  (%rbp,%rcx), %ymm3, %ymm3
    vmovapd %ymm3, (%rbp,%rcx)
    addq    $32, %rcx
    jmp     .Lkv
.Lks:
    # Scalar part for remaining columns
    movq    %rbx, %rcx
.Lkssl:
    cmpq    %r13, %rcx
    jge     .Lksd
    vmulpd  (%r11,%rcx,8), %xmm2, %xmm3
    vaddpd  (%rbp,%rcx,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rbp,%rcx,8)
    addq    $1, %rcx
    jmp     .Lkssl
.Lksd:

    incq    %rax
    jmp     .Lk
.Lkd:

    incq    %r15
    jmp     .Li
.Lend:

    vzeroupper
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
