    .text
    .globl trmv
    .type trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    movq    %rdi, %r8            # n
    movq    %rsi, %r9            # row pointer = L
    xorq    %r10, %r10           # i = 0

    leaq    (,%r8,8), %r11       # n*8  (row stride in bytes)

.Lrow:
    # number of elements in this row: len = i+1
    leaq    1(%r10), %r12        # len
    xorq    %rbx, %rbx           # j = 0

    vxorpd  %xmm0, %xmm0, %xmm0  # acc0 (ymm)
    vxorpd  %xmm1, %xmm1, %xmm1  # acc1 (ymm)

    # how many iterations of 8?
    movq    %r12, %r13
    andq    $-8, %r13            # r13 = len & ~7
    jz      .Ltail4_check

.Lloop8:
    vmovupd (%r9,%rbx,8), %ymm2
    vmovupd 32(%r9,%rbx,8), %ymm3
    vmovupd (%rdx,%rbx,8), %ymm4
    vmovupd 32(%rdx,%rbx,8), %ymm5
    vmulpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %rbx
    cmpq    %r13, %rbx
    jb      .Lloop8

.Ltail4_check:
    vaddpd  %ymm1, %ymm0, %ymm0
    # remaining = len - j
    movq    %r12, %rax
    subq    %rbx, %rax           # rax = remaining
    cmpq    $4, %rax
    jb      .Ltail1_check

    vmovupd (%r9,%rbx,8), %ymm2
    vmovupd (%rdx,%rbx,8), %ymm4
    vmulpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rbx

.Ltail1_check:
    # horizontal sum of ymm0 into xmm0 (scalar)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmpq    %r12, %rbx
    jae     .Lstore

.Lloop1:
    vmovsd  (%r9,%rbx,8), %xmm2
    vmulsd  (%rdx,%rbx,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %rbx
    cmpq    %r12, %rbx
    jb      .Lloop1

.Lstore:
    vmovsd  %xmm0, (%rcx,%r10,8)

    addq    %r11, %r9            # advance row pointer
    addq    $1, %r10
    cmpq    %r8, %r10
    jb      .Lrow

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret
    .size trmv, .-trmv
