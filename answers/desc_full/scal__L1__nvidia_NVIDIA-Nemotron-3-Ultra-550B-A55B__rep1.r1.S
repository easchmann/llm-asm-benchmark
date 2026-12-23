/* scal.s - Scale a double-precision vector by a scalar.
 * 
 * void scal(long n, double a, double *x)
 * 
 * For i = 0 .. n-1: x[i] = a * x[i]
 * 
 * System V AMD64 ABI:
 *   n (long)      -> RDI
 *   a (double)    -> XMM1
 *   x (double *)  -> RDX
 */
.section .text
.global scal
.type scal, @function
.align 16

scal:
    /* Broadcast scalar 'a' (in xmm1) to all four lanes of ymm0 */
    vbroadcastsd %xmm1, %ymm0

    /* Vector loop: process 4 doubles (32 bytes) per iteration */
    mov %rdi, %rcx          /* rcx = n */
    shr $2, %rcx            /* rcx = n / 4 */
    test %rcx, %rcx
    jz  .Lscalar            /* if n < 4, skip vector loop */

.Lvector:
    vmovupd (%rdx), %ymm2           /* load 4 doubles (unaligned) */
    vmulpd %ymm0, %ymm2, %ymm2      /* ymm2 = ymm2 * ymm0 */
    vmovupd %ymm2, (%rdx)           /* store 4 doubles */
    add $32, %rdx                   /* advance pointer by 32 bytes */
    dec %rcx
    jnz .Lvector

    /* Scalar loop: handle remaining 0..3 elements */
.Lscalar:
    mov %rdi, %rax
    and $3, %rax              /* rax = n % 4 */
    test %rax, %rax
    jz  .Ldone

.Lscalar_loop:
    vmovsd (%rdx), %xmm2          /* load one double */
    vmulsd %xmm1, %xmm2, %xmm2    /* multiply by a (still in xmm1) */
    vmovsd %xmm2, (%rdx)          /* store back */
    add $8, %rdx                  /* advance by 8 bytes */
    dec %rax
    jnz .Lscalar_loop

.Ldone:
    vzeroupper                    /* avoid AVX-SSE transition penalty */
    ret

.size scal, .-scal
