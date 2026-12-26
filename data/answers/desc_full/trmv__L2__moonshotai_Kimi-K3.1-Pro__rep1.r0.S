    .text
    .globl trmv
    .type trmv, @function
trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    # r10 = row stride in bytes, r8 = row index i.
    leaq    0(,%rdi,8), %r10
    xorl    %r8d, %r8d

.Lrow_loop:
    # The row has i+1 participating elements.
    leaq    1(%r8), %r11
    movq    %r11, %rax
    andq    $-4, %rax              # End of the four-wide vector portion.
    xorl    %r9d, %r9d             # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0    # Vector accumulator.

.Lvector_loop:
    cmpq    %rax, %r9
    jae     .Lreduce
    vmovupd (%rsi,%r9,8), %ymm1
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .Lvector_loop

.Lreduce:
    # Sum the four accumulator lanes into the low scalar lane of xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_tail:
    cmpq    %r11, %r9
    jae     .Lstore
    vmovsd  (%rsi,%r9,8), %xmm1
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lscalar_tail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    addq    %r10, %rsi             # Advance to the next row of L.
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
