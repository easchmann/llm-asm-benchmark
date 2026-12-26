.section .text
.globl scal
.type scal, @function
.align 16
scal:
    /* System V AMD64 ABI:
     *   rdi = n (long)
     *   xmm0 = a (double)
     *   rsi = x (double *)
     * n >= 1.
     */

    /* Broadcast scalar a to all lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* Compute vector count (n / 4) in rcx */
    movq %rdi, %rcx
    shrq $2, %rcx          /* rcx = n >> 2 */
    testq %rcx, %rcx
    jz 1f                  /* if no full vectors, skip to remainder */

    /* Vector loop: process 4 doubles per iteration */
    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1          /* load 4 doubles */
    vmulpd %ymm0, %ymm1, %ymm1     /* multiply by a */
    vmovupd %ymm1, (%rsi)          /* store back */
    addq $32, %rsi                 /* advance pointer by 4*8 = 32 bytes */
    decq %rcx
    jnz .Lvector_loop

    /* Remainder loop: handle n % 4 elements (0..3) */
1:  movq %rdi, %rcx
    andq $3, %rcx                  /* rcx = n & 3 */
    testq %rcx, %rcx
    jz .Ldone

    .p2align 4
.Lscalar_loop:
    vmovsd (%rsi), %xmm1           /* load one double */
    vmulsd %xmm0, %xmm1, %xmm1     /* multiply by a (xmm0 still holds a) */
    vmovsd %xmm1, (%rsi)           /* store back */
    addq $8, %rsi                  /* advance pointer by 8 bytes */
    decq %rcx
    jnz .Lscalar_loop

.Ldone:
    vzeroupper                     /* avoid AVX-SSE transition penalty */
    ret

.size scal, .-scal
