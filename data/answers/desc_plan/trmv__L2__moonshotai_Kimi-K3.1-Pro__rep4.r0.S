    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    # RDI = n, RSI = current row of L, RDX = x, RCX = current y element
    leaq    (,%rdi,8), %r9          # matrix row stride: 8*n bytes
    xorl    %r8d, %r8d              # i = 0

.Lrow_loop:
    leaq    1(%r8), %r10            # k = i + 1
    vxorpd  %ymm0, %ymm0, %ymm0     # vector dot-product accumulator
    xorl    %r11d, %r11d            # byte offset of current column

    movq    %r10, %rax
    shrq    $2, %rax                # number of full four-column blocks
    testq   %rax, %rax
    jz      .Lreduce

.Lvector_loop:
    vmovupd (%rsi,%r11), %ymm1
    vmovupd (%rdx,%r11), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %r11
    decq    %rax
    jnz     .Lvector_loop

.Lreduce:
    # Sum the four accumulator lanes into the low double of XMM0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    movq    %r10, %rax
    andq    $3, %rax                # scalar tail count: k mod 4
    testq   %rax, %rax
    jz      .Lstore

.Ltail_loop:
    vmovsd  (%rsi,%r11), %xmm1
    vmulsd  (%rdx,%r11), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %r11
    decq    %rax
    jnz     .Ltail_loop

.Lstore:
    vmovsd  %xmm0, (%rcx)

    addq    %r9, %rsi               # advance to the next matrix row
    addq    $8, %rcx                # advance to the next output element
    incq    %r8
    cmpq    %rdi, %r8
    jne     .Lrow_loop

    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
