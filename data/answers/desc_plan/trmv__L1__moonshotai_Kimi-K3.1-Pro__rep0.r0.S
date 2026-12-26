    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    # Compute the row stride before reusing RDI as the row counter.
    leaq    0(,%rdi,8), %rax       # RAX = n * sizeof(double)
    movl    $1, %r8d               # R8 = current row length k = i + 1

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0    # Four-lane accumulator
    xorl    %r9d, %r9d             # j = 0
    movq    %r8, %r10
    andq    $-4, %r10              # Vector endpoint: 4 * floor(k / 4)

.Lvector_loop:
    cmpq    %r10, %r9
    jae     .Lreduce
    vmovupd (%rsi,%r9,8), %ymm1
    vmovupd (%rdx,%r9,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .Lvector_loop

.Lreduce:
    # Reduce the four vector lanes to the low double of XMM0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_tail:
    cmpq    %r8, %r9
    jae     .Lstore
    vmovsd  (%rsi,%r9,8), %xmm1
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lscalar_tail

.Lstore:
    vmovsd  %xmm0, (%rcx)
    addq    %rax, %rsi             # Advance to the next row of L
    addq    $8, %rcx               # Advance to the next output element
    incq    %r8                    # Next row has one more element
    decq    %rdi
    jnz     .Lrow_loop

    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
