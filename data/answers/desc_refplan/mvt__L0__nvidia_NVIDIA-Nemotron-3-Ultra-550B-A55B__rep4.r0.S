/* mvt.S - x86-64 AVX2 implementation of the mvt kernel */
#include <asm/asm.h>

.text
.global mvt
.type mvt, @function

mvt:
    /* Arguments (System V AMD64 ABI):
       rdi = n
       rsi = x1
       rdx = x2
       rcx = y_1
       r8  = y_2
       r9  = A (row-major, n x n)
       All registers are caller-saved. */

    mov     rax, rdi                /* rax = n */
    and     rax, -4                 /* rax = n & -4  (vector loop limit) */
    xor     r10, r10                /* r10 = i = 0 */

.row_loop:
    cmp     r10, rdi                /* if i >= n, done */
    jge     .done

    vxorpd  ymm2, ymm2, ymm2        /* clear accumulator for x1[i] */

    /* Broadcast y_2[i] into ymm3 */
    vmovsd  xmm3, [r8 + 8*r10]      /* load y_2[i] */
    vbroadcastsd ymm3, xmm3         /* ymm3 = [y_2[i], y_2[i], y_2[i], y_2[i]] */

    xor     r11, r11                /* r11 = j = 0 */

.vec_loop:
    cmp     r11, rax                /* if j >= vector_limit, exit vector loop */
    jge     .reduce_vec

    /* Load A[i][j..j+3] */
    vmovupd ymm4, [r9 + 8*r11]
    /* Load y_1[j..j+3] */
    vmovupd ymm5, [rcx + 8*r11]

    /* x1 accumulation: ymm2 += A * y_1 */
    vmulpd  ymm5, ymm4, ymm5
    vaddpd  ymm2, ymm2, ymm5

    /* x2 update: x2[j..j+3] += A * y_2[i] */
    vmulpd  ymm4, ymm4, ymm3        /* ymm4 = A * y_2[i] */
    vmovupd ymm5, [rdx + 8*r11]     /* load x2 segment */
    vaddpd  ymm5, ymm5, ymm4
    vmovupd [rdx + 8*r11], ymm5     /* store back */

    add     r11, 4                  /* j += 4 */
    jmp     .vec_loop

.reduce_vec:
    /* Horizontal sum of ymm2 (4 doubles) into xmm0 */
    vmovapd xmm1, ymm2              /* low 128 bits */
    vextractf128 xmm2, ymm2, 1      /* high 128 bits */
    vaddpd  xmm1, xmm1, xmm2        /* pairwise add */
    vhaddpd xmm1, xmm1, xmm1        /* sum the two lanes */
    vmovsd  xmm0, xmm1              /* xmm0 = scalar sum */

.scalar_loop:
    cmp     r11, rdi                /* if j >= n, exit scalar loop */
    jge     .store_x1

    /* Scalar iteration for column j = r11 */
    movsd   xmm4, [r9 + 8*r11]      /* A[i][j] */

    /* x1 accumulation */
    mulsd   xmm4, [rcx + 8*r11]     /* A[i][j] * y_1[j] */
    addsd   xmm0, xmm4              /* add to scalar accumulator */

    /* x2 update */
    movsd   xmm4, [r9 + 8*r11]      /* reload A[i][j] */
    mulsd   xmm4, xmm3              /* A[i][j] * y_2[i] (xmm3 low 64 bits) */
    addsd   xmm4, [rdx + 8*r11]     /* add to x2[j] */
    movsd   [rdx + 8*r11], xmm4     /* store back */

    inc     r11                     /* j++ */
    jmp     .scalar_loop

.store_x1:
    /* Add accumulated sum to x1[i] */
    addsd   xmm0, [rsi + 8*r10]
    movsd   [rsi + 8*r10], xmm0

    /* Advance to next row: r9 += 8*n */
    lea     r9, [r9 + rdi*8]
    inc     r10                     /* i++ */
    jmp     .row_loop

.done:
    vzeroupper
    ret

.size mvt, .-mvt
