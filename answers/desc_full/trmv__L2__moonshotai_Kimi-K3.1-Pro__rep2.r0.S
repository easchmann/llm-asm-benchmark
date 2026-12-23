    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    movq    %rdi, %r9              # number of rows remaining
    leaq    (,%rdi,8), %r8         # row stride in bytes
    movl    $1, %r10d              # current row length: i + 1

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0    # four partial sums
    xorl    %edi, %edi             # column index j

    movq    %r10, %r11
    andq    $-4, %r11              # largest multiple of 4 <= row length

.Lvector_loop:
    cmpq    %r11, %rdi
    jae     .Lreduce

    vmovupd (%rsi,%rdi,8), %ymm1
    vmulpd  (%rdx,%rdi,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rdi
    jmp     .Lvector_loop

.Lreduce:
    # Reduce the four vector lanes to the low scalar of xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_tail:
    cmpq    %r10, %rdi
    jae     .Lstore

    vmovsd  (%rsi,%rdi,8), %xmm1
    vmulsd  (%rdx,%rdi,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rdi
    jmp     .Lscalar_tail

.Lstore:
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx               # next output element
    addq    %r8, %rsi              # next matrix row
    incq    %r10                   # next row has one more element
    decq    %r9
    jnz     .Lrow_loop

    vzeroupper
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
