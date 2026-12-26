    .text
    .globl  trmv
    .type   trmv, @function
    .p2align 4
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y

    leaq    0(,%rdi,8), %r9       # row stride in bytes
    movq    %rsi, %r10            # pointer to current row of L
    xorl    %r8d, %r8d            # i = 0

    .p2align 4
.Lrow:
    leaq    1(%r8), %rax          # number of valid entries: i + 1
    movq    %r10, %r11            # current position in L
    movq    %rdx, %rsi            # current position in x
    vxorpd  %ymm0, %ymm0, %ymm0   # four vector accumulators

    cmpq    $4, %rax
    jb      .Lreduce

    .p2align 4
.Lvector_loop:
    vmovupd (%r11), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %r11
    addq    $32, %rsi
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lvector_loop

.Lreduce:
    # Reduce the four double-precision accumulators to one scalar.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Handle the remaining zero to three elements, without reading
    # beyond the lower triangle.
    testq   %rax, %rax
    jz      .Lstore

    .p2align 4
.Lscalar_loop:
    vmovsd  (%r11), %xmm1
    vmulsd  (%rsi), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %r11
    addq    $8, %rsi
    decq    %rax
    jnz     .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    addq    %r9, %r10             # advance to the next row of L
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow

    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
