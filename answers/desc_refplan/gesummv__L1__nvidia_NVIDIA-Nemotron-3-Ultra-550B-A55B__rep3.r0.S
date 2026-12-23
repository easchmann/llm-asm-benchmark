#include <sys/asm.h>

/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *   xmm0 = alpha, xmm1 = beta
 */
.section .text
.align 16
.globl gesummv
.type gesummv,@function

gesummv:
        /* rax = n rounded down to multiple of 4 */
        mov     %rdi, %rax
        and     $-4, %rax

        /* row index i = 0 */
        xor     %r10, %r10

.Louter_loop:
        cmp     %rdi, %r10
        jge     .Ldone

        /* clear accumulators for A-row and B-row dot products */
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        /* vectorised inner loop: j = 0 .. rax-1 step 4 */
        xor     %r11, %r11
.Lvec_loop:
        cmp     %rax, %r11
        jge     .Lvec_done

        /* load 4 elements of x */
        vmovupd (%r8,%r11,8), %ymm4

        /* A row */
        vmovupd (%rsi,%r11,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2

        /* B row */
        vmovupd (%rdx,%r11,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3

        add     $4, %r11
        jmp     .Lvec_loop

.Lvec_done:
        /* horizontal reduction of ymm2 -> xmm2 (A-sum) */
        vextractf128 $1, %ymm2, %xmm5
        vaddpd       %xmm5, %xmm2, %xmm2
        vhaddpd      %xmm2, %xmm2, %xmm2

        /* horizontal reduction of ymm3 -> xmm3 (B-sum) */
        vextractf128 $1, %ymm3, %xmm5
        vaddpd       %xmm5, %xmm3, %xmm3
        vhaddpd      %xmm3, %xmm3, %xmm3

        /* scalar tail: j = rax .. n-1 */
        mov     %rax, %r11
.Lscalar_loop:
        cmp     %rdi, %r11
        jge     .Lscalar_done

        movsd   (%r8,%r11,8), %xmm4           /* x[j] */

        movsd   (%rsi,%r11,8), %xmm5
        mulsd   %xmm4, %xmm5
        addsd   %xmm5, %xmm2                  /* A-sum */

        movsd   (%rdx,%r11,8), %xmm5
        mulsd   %xmm4, %xmm5
        addsd   %xmm5, %xmm3                  /* B-sum */

        inc     %r11
        jmp     .Lscalar_loop

.Lscalar_done:
        /* tmp[i] = A-sum */
        movsd   %xmm2, (%rcx,%r10,8)

        /* y[i] = alpha * A-sum + beta * B-sum */
        mulsd   %xmm0, %xmm2                  /* alpha * A-sum */
        mulsd   %xmm1, %xmm3                  /* beta  * B-sum */
        addsd   %xmm3, %xmm2
        movsd   %xmm2, (%r9,%r10,8)

        /* advance to next row (stride = 8 * n) */
        lea     (%rsi,%rdi,8), %rsi
        lea     (%rdx,%rdi,8), %rdx

        inc     %r10
        jmp     .Louter_loop

.Ldone:
        vzeroupper
        ret

.size gesummv, .-gesummv
