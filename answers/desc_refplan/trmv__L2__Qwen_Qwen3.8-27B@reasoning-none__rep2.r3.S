    .text
    .globl trmv
    .p2align 4

trmv:
    /* rdi=n, rsi=L, rdx=x, rcx=y */
    mov     r8, rdi             /* r8 = n */
    mov     r10, rdx            /* r10 = x (original, never modified) */
    xor     r9, r9              /* i = 0 */

row_loop:
    cmp     r9, r8
    jge     done

    /* i = r9 */
    lea     r11, [r9+1]         /* r11 = i+1 = number of valid entries in row */

    /* Compute L row pointer: L + i*n*8 */
    mov     rax, r8             /* rax = n */
    imul    rax, r9             /* rax = i*n */
    shl     rax, 3              /* rax = i*n*8 bytes */
    lea     r12, [rsi + rax]    /* r12 = L row i start */

    /* Clear accumulator */
    vpxor   ymm0, ymm0, ymm0

    /* Vector part: process (i+1) & -4 entries in groups of 4 */
    mov     rax, r11
    and     rax, rax, -4        /* rax = vector entry count (multiple of 4) */
    shr     rax, 2              /* rax = number of 4-element groups */

    /* r12 = L row, r10 = x (original) */
    mov     r13, r12            /* r13 = L row current position */
    mov     r14, r10            /* r14 = x current position */

vloop:
    test    rax, rax
    jz      reduce_ymm
    movapd  ymm1, [r13]
    movapd  ymm2, [r14]
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add     r13, 32
    add     r14, 32
    dec     rax
    jmp     vloop

reduce_ymm:
    /* Reduce ymm0 to scalar */
    vpermilpd ymm1, ymm0, 0x11
    vaddpd    ymm0, ymm0, ymm1
    vpermilpd ymm1, ymm0, 0x88
    vaddpd    ymm0, ymm0, ymm1
    vmovsd  xmm0, ymm0

    /* Scalar part: entries from offset (i+1)&-4 to i */
    lea     rax, [r9+1]
    and     rax, rax, -4        /* rax = vector count */
    sub     r11, rax            /* r11 = scalar count */
    test    r11, r11
    jz      store_y

    /* r13 is at L row + rax*8, r14 is at x + rax*8 */
    mov     r15, r11            /* r15 = scalar count */

scal_loop:
    test    r15, r15
    jz      store_y
    movsd   xmm1, [r13]
    movsd   xmm2, [r14]
    mulsd   xmm1, xmm1, xmm2
    addsd   xmm0, xmm0, xmm1
    add     r13, 8
    add     r14, 8
    dec     r15
    jmp     scal_loop

store_y:
    movsd   [rcx + r9*8], xmm0

    inc     r9
    jmp     row_loop

done:
    vzeroupper
    ret

    .code32
