    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xorl    %r9d, %r9d              # i = 0
    movq    %rsi, %r8               # r8 = pointer to current row of L

    .p2align 4
.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
    xorl    %r10d, %r10d            # j = 0

    leaq    1(%r9), %r11            # row length = i + 1
    movq    %r11, %rax
    andq    $-4, %rax               # length covered by full 4-wide vectors

    .p2align 4
.Lvector_loop:
    cmpq    %rax, %r10
    jae     .Lreduce

    vmovupd (%r8,%r10,8), %ymm1
    vmulpd  (%rdx,%r10,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r10
    jmp     .Lvector_loop

.Lreduce:
    # Reduce the four vector lanes to a scalar in xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Process the remaining 1--3 elements without reading above the diagonal.
    .p2align 4
.Lscalar_loop:
    cmpq    %r11, %r10
    jae     .Lstore

    vmovsd  (%r8,%r10,8), %xmm1
    vmulsd  (%rdx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %r10
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r9,8)      # y[i] = row dot product

    leaq    (%r8,%rdi,8), %r8        # advance L by one row (n doubles)
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lrow_loop

    vzeroupper
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
