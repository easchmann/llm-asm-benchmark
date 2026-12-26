    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
    .align  16
prefix_sum:
    /* System V AMD64 ABI calling convention:
     * rdi = n (count)
     * rsi = a (input array pointer)
     * rdx = out (output array pointer)
     * We must preserve rbx, rbp, r12-r15.
     */

    testq   %rdi, %rdi
    jle     .Ldone              /* n <= 0 (though spec says n >= 1) */

    /* --- Scalar prologue: align output to 32‑byte boundary --- */
    movq    %rdx, %rcx          /* current out pointer */
    andq    $31, %rcx           /* offset from 32‑byte alignment */
    jz      .Laligned           /* already aligned */

    /* Number of elements to process before alignment (1–3) */
    shrq    $3, %rcx            /* bytes -> elements */
    subq    $4, %rcx
    negq    %rcx                /* rcx = 4 - (offset/8)  => 1,2,3 */

    cmpq    %rdi, %rcx
    cmovg   %rdi, %rcx          /* don't read past n */
    testq   %rcx, %rcx
    jz      .Laligned

    /* Scalar loop for alignment */
    xorq    %rax, %rax          /* running sum */
    movq    %rsi, %r8           /* input pointer */
    movq    %rdx, %r9           /* output pointer */
.Lalign_loop:
    addq    (%r8), %rax
    movq    %rax, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lalign_loop

    /* Update pointers and remaining count */
    movq    %r8, %rsi
    movq    %r9, %rdx
    subq    %rcx, %rdi          /* n -= processed */
    jz      .Ldone

.Laligned:
    /* --- Vectorised core (AVX2, 256‑bit = 4 x int64) --- */
    vxorpd  %ymm0, %ymm0, %ymm0      /* running sum vector (zero) */
    vxorpd  %ymm1, %ymm1, %ymm1      /* zero constant */
    movq    %rdi, %rcx
    shrq    $2, %rcx                 /* number of 4‑element vectors */
    jz      .Lscalar_tail

.Lvec_loop:
    vmovdqu (%rsi), %ymm2            /* load 4 elements (unaligned ok) */
    vpaddq  %ymm0, %ymm2, %ymm2      /* add running sum */
    vmovdqu %ymm2, (%rdx)            /* store */

    /* Broadcast the last lane (element 3) to all lanes for next iter */
    vpermq  $0xFF, %ymm2, %ymm0      /* 0xFF = 11 11 11 11b -> lane 3 */

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvec_loop

    /* --- Scalar tail (0–3 elements) --- */
.Lscalar_tail:
    andq    $3, %rdi
    jz      .Ldone

    /* Extract the scalar running sum from lane 3 of ymm0 */
    vmovq   %xmm0, %rax              /* low 64 bits = lane 0, but we need lane 3 */
    vextracti128 $1, %ymm0, %xmm1    /* high 128 bits */
    vmovq   %xmm1, %rax              /* lane 2 */
    vpextrq $1, %xmm1, %rax          /* lane 3 -> rax */

.Ltail_loop:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
