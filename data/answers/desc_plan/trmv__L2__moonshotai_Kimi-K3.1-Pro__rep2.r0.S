    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = current row of L, rdx = x, rcx = current y element
    leaq    0(,%rdi,8), %r10       # row stride in bytes
    movq    $1, %r8                # active length of current row: i + 1
    movq    %rdi, %r9              # rows remaining

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0    # vector accumulator
    xorl    %r11d, %r11d           # j = 0
    movq    %r8, %rax
    andq    $-4, %rax              # vectorized length, rounded down to 4

.Lvector_test:
    cmpq    %rax, %r11
    jae     .Lreduce

    vmovupd (%rsi,%r11,8), %ymm1
    vmovupd (%rdx,%r11,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r11
    jmp     .Lvector_test

.Lreduce:
    # Sum the four accumulator lanes into the low double of xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_test:
    cmpq    %r8, %r11
    jae     .Lstore

    vmovsd  (%rsi,%r11,8), %xmm1
    vmulsd  (%rdx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %r11
    jmp     .Lscalar_test

.Lstore:
    vmovsd  %xmm0, (%rcx)

    addq    %r10, %rsi             # next full row-major matrix row
    addq    $8, %rcx               # next output element
    incq    %r8                    # next row has one more active element
    decq    %r9
    jne     .Lrow_loop

    vzeroupper
    ret
    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
