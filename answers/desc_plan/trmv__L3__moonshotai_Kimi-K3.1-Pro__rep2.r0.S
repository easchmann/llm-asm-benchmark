    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    # r8  = address of the current matrix row
    # r9  = matrix row stride in bytes (8*n)
    # r10 = number of valid elements in the current row
    # r11 = number of rows remaining
    movq    %rsi, %r8
    movq    %rdi, %r9
    salq    $3, %r9
    movl    $1, %r10d
    movq    %rdi, %r11

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax                  # j = 0

    # Process groups of four valid elements.
    movq    %r10, %rsi
    andq    $-4, %rsi                   # vector limit = m & ~3
    cmpq    %rsi, %rax
    jae     .Lreduce

.Lvector_loop:
    vmovupd (%r8,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rsi, %rax
    jb      .Lvector_loop

.Lreduce:
    # Horizontally sum the four accumulator lanes.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Handle the remaining zero to three elements.
    cmpq    %r10, %rax
    jae     .Lstore

.Lscalar_loop:
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %r10, %rax
    jb      .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    addq    %r9, %r8
    incq    %r10
    decq    %r11
    jnz     .Lrow_loop

    vzeroupper
    ret
    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
