    .text
    .globl  trmv
    .type   trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    xorq    %r8, %r8                # i = 0
    movq    %rdi, %rax
    shlq    $3, %rax                # row stride in bytes = n*8
    movq    %rsi, %r9               # r9 = &L[i][0]

.Lrow:
    leaq    1(%r8), %r11            # len = i + 1
    vxorpd  %ymm0, %ymm0, %ymm0     # acc0
    vxorpd  %ymm1, %ymm1, %ymm1     # acc1
    xorq    %r10, %r10              # j = 0

    # main loop: 8 elements per iteration
.Lv8:
    leaq    8(%r10), %rsi
    cmpq    %r11, %rsi
    ja      .Lv4
    vmovupd   (%r9,%r10,8), %ymm2
    vmovupd 32(%r9,%r10,8), %ymm3
    vmulpd    (%rdx,%r10,8), %ymm2, %ymm2
    vmulpd  32(%rdx,%r10,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    movq    %rsi, %r10
    jmp     .Lv8

    # at most one block of 4
.Lv4:
    leaq    4(%r10), %rsi
    cmpq    %r11, %rsi
    ja      .Lhsum
    vmovupd (%r9,%r10,8), %ymm2
    vmulpd  (%rdx,%r10,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    movq    %rsi, %r10

.Lhsum:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # scalar tail
.Ltail:
    cmpq    %r11, %r10
    jae     .Lstore
    vmovsd  (%r9,%r10,8), %xmm2
    vmulsd  (%rdx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r10
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    addq    %rax, %r9               # next row
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow

    vzeroupper
    ret
    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
