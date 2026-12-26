/*
 * trmv: y = L x, where L is an n x n lower-triangular matrix stored row-major.
 *
 * System V x86-64 calling convention:
 *   rdi = n
 *   rsi = L (const double *)
 *   rdx = x (const double *)
 *   rcx = y (double *)
 *
 * AVX (256-bit) implementation.
 */

    .text
    .globl trmv
    .p2align 4

trmv:
    /*
     * Registers (System V caller-saved):
     *   rdi = n
     *   rsi = L base
     *   rdx = x
     *   rcx = y
     *   r8  = row index i
     *   r9  = loop counter / temp
     *   r10 = i + 1
     *   r11 = r10 & -4
     *   rax = byte offset / temp
     *
     * ymm0 = accumulator
     * ymm1, ymm2 = temporaries
     */

    mov     r8, rdi            /* r8 = n, also used for row loop */
    mov     r10, rsi           /* r10 = L base */
    mov     r11, rdx           /* r11 = x */
    mov     r9, rcx            /* r9 = y */

    xor     rax, rax           /* i = 0 */

    /* Precompute 8*n for row stride */
    mov     r10, r10           /* r10 will be reused, save L base in r11? No, r11 is x */
    /* Let me use a different register plan */
    
    /* Start over with clean register allocation */
    
    /* r10 = L base, r11 = x, r12 = y, r13 = n, r14 = row pointer */
    /* r8 = i, r9 = temp, rax = temp */
    
    mov     r13, rdi           /* r13 = n */
    mov     r10, rsi           /* r10 = L base */
    mov     r11, rdx           /* r11 = x */
    mov     r12, rcx           /* r12 = y */
    mov     r14, rsi           /* r14 = current row pointer, starts at L */
    xor     r8, r8             /* i = 0 */

row_loop:
    cmp     r8, r13
    jge     done

    /* i = r8 */
    lea     rax, [r8 + 1]      /* rax = i + 1 */
    and     rax, rax, -4       /* rax = (i+1) & -4, vector part length */

    /* Clear accumulator */
    vpxor   ymm0, ymm0, ymm0

    /* Vector part: process rax entries in groups of 4 */
    mov     r9, rax
    shr     r9, 2              /* r9 = rax/4 groups */

    xor     rax, rax           /* rax = byte offset */

vloop:
    test    r9, r9
    jz      reduce_ymm

    movapd  ymm1, [r14 + rax]
    movapd  ymm2, [r11 + rax]
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add     rax, 32
    dec     r9
    jmp     vloop

reduce_ymm:
    /* Reduce ymm0 (4 lanes) to a single scalar in xmm0 */
    /* ymm0 = [a, b, c, d] */
    vpshufd ymm1, ymm0, 0x4e   /* [c, d, a, b] */
    vaddpd  ymm0, ymm0, ymm1   /* [a+c, b+d, a+c, b+d] */
    vpshufd ymm1, ymm0, 0x39   /* [b+d, b+d, a+c, a+c] */
    vaddpd  ymm0, ymm0, ymm1   /* all lanes = sum */

    /* Extract lane 0 to xmm0 */
    /* Use vmovq to get lower 64 bits */
    vmovq   rax, ymm0
    vmovq   xmm0, rax

    /* Scalar part: remaining = (i+1) - rax_original entries */
    /* Recompute: remaining = (r8+1) - ((r8+1)&-4) */
    lea     r9, [r8 + 1]
    and     r10, r9, -4        /* r10 = vector part length */
    sub     r9, r10            /* r9 = remaining scalar count */

    /* j starts at r10 */
    mov     rax, r10

scal_loop:
    test    r9, r9
    jz      store_y

    movsd   xmm1, [r14 + rax*8]
    movsd   xmm2, [r11 + rax*8]
    mulsd   xmm1, xmm1, xmm2
    addsd   xmm0, xmm0, xmm1
    inc     rax
    dec     r9
    jmp     scal_loop

store_y:
    /* Store to y[i] */
    movsd   [r12 + r8*8], xmm0

    /* Advance to next row */
    inc     r8
    /* Advance r14 by 8*n */
    lea     rax, [r13*8]
    add     r14, rax

    jmp     row_loop

done:
    vzeroupper
    ret

    .code
