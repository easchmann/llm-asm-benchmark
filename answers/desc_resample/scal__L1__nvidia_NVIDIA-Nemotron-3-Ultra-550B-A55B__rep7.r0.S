.section .text
.globl scal
.type scal, @function
scal:
    /* System V AMD64 ABI calling convention:
     *   rdi = n (long)
     *   xmm0 = a (double)
     *   rsi = x (double *)
     */

    /* Broadcast scalar 'a' to all 4 lanes of YMM0 */
    vbroadcastsd %xmm0, %ymm0

    /* Copy n to rcx for loop counter */
    mov %rdi, %rcx

    /* If n < 4, jump to scalar/vector cleanup */
    cmp $4, %rcx
    jl .L_cleanup_2

    /* Main vector loop: process 4 doubles (32 bytes) per iteration */
    .p2align 4
.L_loop_4:
    vmovupd (%rsi), %ymm1       /* Load 4 doubles */
    vmulpd %ymm0, %ymm1, %ymm1  /* Multiply by a */
    vmovupd %ymm1, (%rsi)       /* Store 4 doubles */

    add $32, %rsi               /* Advance pointer by 4*8 bytes */
    sub $4, %rcx                /* Decrement counter by 4 */
    cmp $4, %rcx
    jge .L_loop_4

    /* Handle remainder (0-3 elements) */
    test %rcx, %rcx
    je .L_done

    /* Process 2 elements if remainder >= 2 */
    cmp $2, %rcx
    jl .L_cleanup_1

    vmovupd (%rsi), %xmm1       /* Load 2 doubles */
    vmulpd %xmm0, %xmm1, %xmm1  /* Multiply by a */
    vmovupd %xmm1, (%rsi)       /* Store 2 doubles */

    add $16, %rsi
    sub $2, %rcx

.L_cleanup_1:
    /* Process final element if remainder == 1 */
    test %rcx, %rcx
    je .L_done

    vmovsd (%rsi), %xmm1        /* Load 1 double */
    vmulsd %xmm0, %xmm1, %xmm1  /* Multiply by a */
    vmovsd %xmm1, (%rsi)        /* Store 1 double */

.L_done:
    ret

/* Cleanup for n = 1, 2, 3 */
.L_cleanup_2:
    cmp $2, %rcx
    jl .L_cleanup_1

    /* n is 2 or 3 */
    vmovupd (%rsi), %xmm1
    vmulpd %xmm0, %xmm1, %xmm1
    vmovupd %xmm1, (%rsi)

    add $16, %rsi
    sub $2, %rcx
    jmp .L_cleanup_1

.size scal, .-scal
