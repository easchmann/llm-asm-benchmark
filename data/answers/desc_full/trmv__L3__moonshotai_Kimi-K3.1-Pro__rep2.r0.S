    .text
    .globl  trmv
    .type   trmv, @function
    .p2align 4

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    leaq    (,%rdi,8), %r8          # row stride in bytes
    movq    %rsi, %r9               # current row of L
    xorl    %r10d, %r10d            # i = 0

.Lrow_loop:
    # The current row has i+1 valid elements.  Process groups of four.
    movq    %r10, %rax
    incq    %rax                    # row length = i+1
    andq    $-4, %rax               # end index of the vectorized part
    xorl    %r11d, %r11d            # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0     # four partial sums

    testq   %rax, %rax
    je      .Lreduce

    .p2align 4
.Lvector_loop:
    vmovupd (%r9,%r11,8), %ymm1
    vmulpd  (%rdx,%r11,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .Lvector_loop

.Lreduce:
    # Horizontally sum the four partial sums into xmm0[0].
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Handle the remaining zero to three elements.
.Lscalar_loop:
    cmpq    %r10, %r11
    ja      .Lstore
    vmovsd  (%r9,%r11,8), %xmm1
    vmulsd  (%rdx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    addq    %r8, %r9                # advance to the next matrix row
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
