    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r8, %r8            # i = 0
    movq    %rsi, %r9           # row pointer = L + i*n*8

.Lrow:
    leaq    1(%r8), %r10        # len = i+1
    xorq    %r11, %r11          # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    movq    %r10, %rax
    andq    $-8, %rax           # count of elements handled by 8-wide loop
    jz      .Ltail4_setup

.Lloop8:
    vmovupd (%r9,%r11,8), %ymm2
    vmovupd 32(%r9,%r11,8), %ymm3
    vmovupd (%rdx,%r11,8), %ymm4
    vmovupd 32(%rdx,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %r11
    cmpq    %rax, %r11
    jb      .Lloop8

.Ltail4_setup:
    vaddpd  %ymm1, %ymm0, %ymm0

    # remaining = len - j ; handle 4 at a time
    movq    %r10, %rax
    subq    %r11, %rax
    cmpq    $4, %rax
    jb      .Lhoriz

.Lloop4:
    vmovupd (%r9,%r11,8), %ymm2
    vmovupd (%rdx,%r11,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r11
    movq    %r10, %rax
    subq    %r11, %rax
    cmpq    $4, %rax
    jae     .Lloop4

.Lhoriz:
    # horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # scalar tail
    cmpq    %r10, %r11
    jae     .Lstore

.Lloop1:
    vmovsd  (%r9,%r11,8), %xmm2
    vmulsd  (%rdx,%r11,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %r11
    cmpq    %r10, %r11
    jb      .Lloop1

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    leaq    (%r9,%rdi,8), %r9   # advance to next row
    addq    $1, %r8
    cmpq    %rdi, %r8
    jb      .Lrow

.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
