    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # R11 = n rounded down to a multiple of four.
    movq    %rdi, %r11
    andq    $-4, %r11

    # R10 = row index i. RSI and RDX are the current A and B row pointers.
    xorl    %r10d, %r10d

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2       # A dot-product accumulator
    vxorpd  %ymm3, %ymm3, %ymm3       # B dot-product accumulator
    xorl    %eax, %eax                # j = 0

    cmpq    %r11, %rax
    jae     .Lreduce

.Lvector_loop:
    vmovupd (%r8,%rax,8), %ymm4       # x[j..j+3]

    vmovupd (%rsi,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%rdx,%rax,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lvector_loop

.Lreduce:
    # Reduce the four A lanes to a scalar in XMM2.
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Reduce the four B lanes to a scalar in XMM3.
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    # Handle the remaining zero to three elements.
    movq    %r11, %rax
    cmpq    %rdi, %rax
    jae     .Lscale_store

.Lscalar_loop:
    vmovsd  (%r8,%rax,8), %xmm4

    vmovsd  (%rsi,%rax,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  (%rdx,%rax,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar_loop

.Lscale_store:
    vmulsd  %xmm0, %xmm2, %xmm2       # alpha * (A row dot x)
    vmulsd  %xmm1, %xmm3, %xmm3       # beta  * (B row dot x)
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)

    # Advance both matrix pointers by one row (8*n bytes).
    leaq    (%rsi,%rdi,8), %rsi
    leaq    (%rdx,%rdi,8), %rdx

    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
