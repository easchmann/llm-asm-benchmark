.text
.globl spark_cfldt
.type spark_cfldt,@function

spark_cfldt:
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
    xorpd   %xmm2, %xmm2        /* max rate accumulator */
    movsd   %xmm0, %xmm3        /* save dx */
    movsd   %xmm1, %xmm4        /* save cfl */

    xorq    %rax, %rax          /* loop index */
    testq   %rdi, %rdi
    jle     .Ldone_loop

.Lloop:
    movq    %rax, %rcx
    imulq   $56, %rcx, %rcx     /* 7*8 = 56 bytes per cell */
    addq    %rsi, %rcx

    movsd   (%rcx), %xmm5       /* density */
    movsd   8(%rcx), %xmm6      /* x-velocity */
    movsd   32(%rcx), %xmm7     /* pressure */
    movsd   40(%rcx), %xmm8     /* gamma */

    /* abs velocity */
    movapd  %xmm6, %xmm9
    andpd   .Labsmask(%rip), %xmm9

    /* sound speed: sqrt(gamma * pressure / density) */
    mulsd   %xmm7, %xmm8        /* gamma*pressure */
    divsd   %xmm5, %xmm8        /* / density */
    sqrtsd  %xmm8, %xmm8

    addsd   %xmm8, %xmm9        /* |vx| + c */
    divsd   %xmm3, %xmm9        /* / dx */

    maxsd   %xmm9, %xmm2

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone_loop:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm2, %xmm0
    je      .Lzero_rate

    movsd   %xmm4, %xmm0
    divsd   %xmm2, %xmm0
    ret

.Lzero_rate:
    movq    $0x7FEFFFFFFFFFFFFF, %rax
    movq    %rax, %xmm0
    ret

.align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

.size spark_cfldt, .-spark_cfldt
