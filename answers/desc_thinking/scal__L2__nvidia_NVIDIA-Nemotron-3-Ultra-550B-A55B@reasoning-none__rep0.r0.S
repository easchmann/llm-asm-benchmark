.text
.globl scal
.type scal, @function
scal:
    /* Arguments (System V AMD64 ABI):
     *   rdi = n (long)
     *   xmm0 = a (double)
     *   rsi = x (double *)
     */
    testq   %rdi, %rdi
    jle     .Lend

    vmovsd  %xmm0, %xmm1          # broadcast scalar 'a' to xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1   # duplicate to upper 128 bits

    movq    %rdi, %rcx
    shrq    $3, %rcx              # rcx = n / 8  (4 doubles per YMM)
    je      .Lremainder

.Lvec_loop:
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    decq    %rcx
    jne     .Lvec_loop

.Lremainder:
    andq    $7, %rdi              # rdi = n % 8
    je      .Lend

    # Process remaining 1-7 elements with scalar code
    movsd   (%rsi), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rsi)
    decq    %rdi
    je      .Lend

    movsd   8(%rsi), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%rsi)
    decq    %rdi
    je      .Lend

    movsd   16(%rsi), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rsi)
    decq    %rdi
    je      .Lend

    movsd   24(%rsi), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rsi)
    decq    %rdi
    je      .Lend

    movsd   32(%rsi), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rsi)
    decq    %rdi
    je      .Lend

    movsd   40(%rsi), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 40(%rsi)
    decq    %rdi
    je      .Lend

    movsd   48(%rsi), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 48(%rsi)

.Lend:
    vzeroupper
    ret
.size scal, .-scal
