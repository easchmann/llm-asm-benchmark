/* axpy.s - x86-64 AVX2 implementation of void axpy(long n, double a, const double *x, double *y) */

.text
.globl axpy
.type axpy, @function
axpy:
    /* SysV calling convention:
       %rdi = n
       %xmm0 = a
       %rsi = x
       %rdx = y
    */

    /* Save a in %xmm1 for repeated use */
    vmovsd %xmm0, %xmm1

    /* n -> %rcx (remaining count) */
    mov %rdi, %rcx

    /* Broadcast a to %ymm2 (4 doubles) */
    vbroadcastsd %xmm1, %ymm2

    /* Main vector loop: process 4 doubles per iteration */
    /* Loop while %rcx >= 4 */
    cmp $4, %rcx
    jb .Lscalar_remainder

.Lvector_loop:
    /* Load 4 doubles from x into %ymm1 */
    vmovupd (%rsi), %ymm1
    /* Load 4 doubles from y into %ymm0 */
    vmovupd (%rdx), %ymm0
    /* %ymm1 = x * a (three-operand form) */
    vmulpd %ymm2, %ymm1, %ymm1
    /* %ymm0 = y + x*a (three-operand form) */
    vaddpd %ymm1, %ymm0, %ymm0
    /* Store result back to y */
    vmovupd %ymm0, (%rdx)

    /* Advance pointers by 32 bytes (4 * 8) */
    add $32, %rsi
    add $32, %rdx
    /* Decrement count by 4 */
    sub $4, %rcx

    cmp $4, %rcx
    jae .Lvector_loop

.Lscalar_remainder:
    /* Handle remaining 0-3 elements with scalar operations */
    test %rcx, %rcx
    jz .Ldone

.Lscalar_loop:
    /* Load scalar double from x */
    vmovsd (%rsi), %xmm3
    /* Load scalar double from y */
    vmovsd (%rdx), %xmm4
    /* Compute y = y + a * x (three-operand form) */
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm4, %xmm4
    /* Store back to y */
    vmovsd %xmm4, (%rdx)

    add $8, %rsi
    add $8, %rdx
    dec %rcx
    test %rcx, %rcx
    jnz .Lscalar_loop

.Ldone:
    /* vzeroupper to avoid transition penalty from AVX to SSE */
    vzeroupper
    ret

.size axpy, .-axpy
