.section .text
.globl trmv
.type trmv, @function
.align 16
trmv:
    /* rdi = n, rsi = L, rdx = x, rcx = y */
    mov     %rdi, %rax          /* rax = n */
    shl     $3, %rax            /* rax = 8*n (row stride in bytes) */
    xor     %r8, %r8            /* r8 = i = 0 */

.outer_loop:
    cmp     %rdi, %r8
    jge     .done               /* if i >= n, exit */

    lea     1(%r8), %r10        /* r10 = i + 1 */
    mov     %r10, %r11
    and     $-4, %r11           /* r11 = (i+1) & -4 (multiple of 4) */

    vxorpd  %ymm0, %ymm0, %ymm0 /* clear accumulator */
    xor     %r9, %r9            /* r9 = j = 0 */

.vector_loop:
    cmp     %r11, %r9
    jge     .vector_done        /* if j >= r11, exit vector loop */

    vmovupd (%rsi, %r9, 8), %ymm1       /* load L[i][j..j+3] */
    vmulpd  (%rdx, %r9, 8), %ymm1, %ymm1 /* multiply by x[j..j+3] */
    vaddpd  %ymm1, %ymm0, %ymm0          /* accumulate */

    add     $4, %r9
    jmp     .vector_loop

.vector_done:
    /* horizontal sum of ymm0 into xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   /* xmm0[0] = sum of 4 lanes */

.scalar_loop:
    cmp     %r10, %r9
    jge     .scalar_done          /* if j >= i+1, exit scalar loop */

    movsd   (%rsi, %r9, 8), %xmm1 /* load L[i][j] */
    mulsd   (%rdx, %r9, 8), %xmm1 /* multiply by x[j] */
    addsd   %xmm1, %xmm0          /* accumulate */

    inc     %r9
    jmp     .scalar_loop

.scalar_done:
    movsd   %xmm0, (%rcx, %r8, 8) /* store y[i] */

    add     %rax, %rsi            /* advance to next row */
    inc     %r8
    jmp     .outer_loop

.done:
    vzeroupper
    ret

.size trmv, .-trmv
