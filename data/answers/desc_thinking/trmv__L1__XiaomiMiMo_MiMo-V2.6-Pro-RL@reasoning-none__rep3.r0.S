    .text
    .globl trmv
    .type trmv, @function
    # void trmv(long n, const double *L, const double *x, double *y)
    #   rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    xorl    %r8d, %r8d              # i = 0
.Lrow:
    cmpq    %rdi, %r8               # if (i >= n) done
    jge     .Ldone

    # rsi points to &L[i][0]
    movq    %r8, %rax
    imulq   %rdi, %rax              # i * n
    leaq    (%rsi,%rax,8), %r9      # r9 = row pointer L + 8*i*n

    vpxor   %ymm8, %ymm8, %ymm8     # acc315:0
    vpxor   %ymm9, %ymm9, %ymm9     # acc320:8
    vpxor   %ymm10, %ymm10, %ymm10  # acc312:16  (4 ymm accumulators)
    vpxor   %ymm11, %ymm11, %ymm11  # acc328:24

    movq    %r8, %r10               # len = i + 1
    addq    $1, %r10
    movq    %r10, %r11              # nvec = len / 8
    shrq    $3, %r11
    movq    %r10, %rax              # rem = len % 8
    andq    $7, %rax

    testq   %r11, %r11
    jz      .Ltail                  # no full 8-element blocks

    leaq    (%r9,%r11,64), %r12     # r12 = row end after vector loop
    movq    %rdx, %r13              # xm = x
.Lvec:
    vmovupd (%r9), %ymm0            # L0..L7
    vmovupd (%r13), %ymm1           # x0..x7
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm8, %ymm8

    vmovupd 32(%r9), %ymm0
    vmovupd 32(%r13), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm9, %ymm9

    vmovupd 64(%r9), %ymm0
    vmovupd 64(%r13), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm10, %ymm10

    vmovupd 96(%r9), %ymm0
    vmovupd 96(%r13), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm11, %ymm11

    addq    $128, %r9
    addq    $128, %r13
    cmpq    %r12, %r9
    jb      .Lvec

    vaddpd  %ymm9, %ymm8, %ymm8
    vaddpd  %ymm11, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm8, %ymm8

    vextractf128 $1, %ymm8, %xmm1
    vaddpd  %xmm1, %xmm8, %xmm8

.Ltail:
    testq   %rax, %rax
    jz      .Lreduce

    movq    %rax, %r11
    vmovupd (%r9), %ymm0            # up to 4 elements; upper lanes are safe: len>=5 -> rem<=3
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %xmm8, %xmm8

    addq    $32, %r9
    addq    $32, %rdx
    subq    $4, %r11
    jle     .Lreduce

    vmovsd  (%r9), %xmm0
    vmulsd  (%rdx), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm8, %xmm8
    cmpq    $1, %r11
    jle     .Lreduce

    vmovsd  8(%r9), %xmm0
    vmulsd  8(%rdx), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm8, %xmm8
    cmpq    $2, %r11
    jle     .Lreduce

    vmovsd  16(%r9), %xmm0
    vmulsd  16(%rdx), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm8, %xmm8

.Lreduce:
    vunpckhpd %xmm8, %xmm8, %xmm1   # hi = acc[1]
    addsd   %xmm1, %xmm8            # acc[0] + acc[1]
    movhlps %xmm8, %xmm1            # hi = acc[2]
    addsd   %xmm1, %xmm8            # ...+ acc[2]
    movhlps %xmm8, %xmm1            # hi = acc[3]  (it lands there after addsd)
    addsd   %xmm1, %xmm8            # ...+ acc[3]

    movsd   %xmm8, (%rcx,%r8,8)     # y[i] = sum

    addq    $1, %r8
    jmp     .Lrow

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack, "", @progbits
