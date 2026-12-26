    .text
    .globl trmv
    .type   trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %r8            # r8 = row pointer = L + i*n*8
    xorq    %r9, %r9             # r9 = i

.Lrow_loop:
    leaq    1(%r9), %r10         # len = i+1 elements to process
    xorq    %r11, %r11           # j = 0
    vxorpd  %xmm0, %xmm0, %xmm0  # scalar/low accumulator
    vxorpd  %ymm1, %ymm1, %ymm1  # acc0
    vxorpd  %ymm2, %ymm2, %ymm2  # acc1
    vxorpd  %ymm3, %ymm3, %ymm3  # acc2
    vxorpd  %ymm4, %ymm4, %ymm4  # acc3

    movq    %r10, %rax
    andq    $-16, %rax           # count rounded down to multiple of 16
    jz      .Ltail8_check

.Lloop16:
    vmovupd 0(%r8,%r11,8), %ymm5
    vmovupd 32(%r8,%r11,8), %ymm6
    vmovupd 64(%r8,%r11,8), %ymm7
    vmovupd 96(%r8,%r11,8), %ymm8
    vmulpd  0(%rdx,%r11,8), %ymm5, %ymm5
    vmulpd  32(%rdx,%r11,8), %ymm6, %ymm6
    vmulpd  64(%rdx,%r11,8), %ymm7, %ymm7
    vmulpd  96(%rdx,%r11,8), %ymm8, %ymm8
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm8, %ymm4, %ymm4
    addq    $16, %r11
    cmpq    %rax, %r11
    jb      .Lloop16

.Ltail8_check:
    # combine the four accumulators
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    movq    %r10, %rax
    subq    %r11, %rax           # remaining elements
    cmpq    $8, %rax
    jb      .Ltail4_check

    vmovupd 0(%r8,%r11,8), %ymm5
    vmovupd 32(%r8,%r11,8), %ymm6
    vmulpd  0(%rdx,%r11,8), %ymm5, %ymm5
    vmulpd  32(%rdx,%r11,8), %ymm6, %ymm6
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm1, %ymm1
    addq    $8, %r11

.Ltail4_check:
    movq    %r10, %rax
    subq    %r11, %rax
    cmpq    $4, %rax
    jb      .Lreduce

    vmovupd 0(%r8,%r11,8), %ymm5
    vmulpd  0(%rdx,%r11,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $4, %r11

.Lreduce:
    vextractf128 $1, %ymm1, %xmm6
    vaddpd  %xmm6, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # scalar remainder (0..3 elements)
    cmpq    %r10, %r11
    jae     .Lstore

.Lscalar:
    vmovsd  0(%r8,%r11,8), %xmm5
    vmulsd  0(%rdx,%r11,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    incq    %r11
    cmpq    %r10, %r11
    jb      .Lscalar

.Lstore:
    vmovsd  %xmm0, (%rcx,%r9,8)

    leaq    (%r8,%rdi,8), %r8    # advance to next row
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
