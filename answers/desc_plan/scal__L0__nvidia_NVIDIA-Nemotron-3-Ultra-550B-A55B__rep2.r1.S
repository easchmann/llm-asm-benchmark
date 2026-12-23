.text
.globl scal
.type scal, @function

scal:
    /* 
     * System V AMD64 calling convention:
     *   %rdi = n (long)
     *   %rsi = x (double *)
     *   %xmm0 = a (double)
     * Return: void
     */
    movq    %rsi, %rax            /* %rax = pointer to current element */
    movq    %rdi, %rcx            /* %rcx = n */
    shrq    $2, %rcx              /* %rcx = n / 4 (vector loop count) */
    andq    $3, %rdi              /* %rdi = n % 4 (remainder count) */

    vbroadcastsd %xmm0, %ymm0     /* %ymm0 = {a, a, a, a} */

    testq   %rcx, %rcx
    jz      .Lremainder

.Lvector_loop:
    vmovupd (%rax), %ymm1         /* load 4 doubles */
    vmulpd  %ymm0, %ymm1, %ymm1   /* multiply by a */
    vmovupd %ymm1, (%rax)         /* store 4 doubles */
    addq    $32, %rax             /* advance pointer by 32 bytes */
    decq    %rcx
    jnz     .Lvector_loop

.Lremainder:
    testq   %rdi, %rdi
    jz      .Ldone
    movq    %rdi, %rcx            /* %rcx = remainder count (1..3) */

.Lscalar_loop:
    vmovsd  (%rax), %xmm1         /* load 1 double */
    vmulsd  %xmm0, %xmm1, %xmm1   /* multiply by a */
    vmovsd  %xmm1, (%rax)         /* store 1 double */
    addq    $8, %rax              /* advance pointer by 8 bytes */
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                    /* clear upper YMM state for caller */
    ret

.size scal, .-scal
