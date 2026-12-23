    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    movq    %rdi, %r8              # rows remaining
    movq    $1, %r9                # current row length m = i + 1
    movq    %rdi, %r10
    shlq    $3, %r10               # matrix row pitch in bytes: 8*n

.Lrow_loop:
    movq    %r9, %rax
    andq    $-4, %rax              # vec_end = m rounded down to multiple of 4
    xorl    %r11d, %r11d           # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0    # vector accumulator = 0

    testq   %rax, %rax
    je      .Lreduce

.Lvector_loop:
    vmovupd (%rsi,%r11,8), %ymm1
    vmovupd (%rdx,%r11,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .Lvector_loop

.Lreduce:
    # Sum the four accumulator lanes into the low double of xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # j is vec_end here; process the remaining m % 4 elements.
    cmpq    %r9, %r11
    jae     .Lstore

.Lscalar_loop:
    vmovsd  (%rsi,%r11,8), %xmm1
    vmulsd  (%rdx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    cmpq    %r9, %r11
    jb      .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%rcx)

    addq    %r10, %rsi             # next matrix row
    addq    $8, %rcx               # next output element
    incq    %r9                    # next row is one element longer
    decq    %r8
    jnz     .Lrow_loop

    vzeroupper
    ret
    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
