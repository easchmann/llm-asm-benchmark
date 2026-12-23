/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:   %rdi = n,  %xmm0 = a,  %rsi = x
 * Computes:  x[i] = a * x[i],  i = 0 .. n-1  (in place)
 *
 * Strategy:
 *   - broadcast a into ymm0 (4 doubles)
 *   - process the n & 7 leftover elements with scalar SSE
 *   - process the remaining (multiple of 8) elements with 2x-unrolled
 *     256-bit AVX operations using unaligned loads/stores
 */

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        testq   %rdi, %rdi              /* nothing to do if n <= 0   */
        jle     .Ldone

        vbroadcastsd %xmm0, %ymm0       /* ymm0 = [a, a, a, a]       */

        movq    %rdi, %rcx
        andq    $7, %rcx                /* rcx = n & 7 (tail count)  */
        xorl    %eax, %eax              /* i = 0                     */
        testq   %rcx, %rcx
        je      .Lvec_setup

        /* ---- scalar head: n & 7 elements (at most 7) ---- */
.Ltail:
        vmulsd  (%rsi,%rax,8), %xmm0, %xmm1
        vmovsd  %xmm1, (%rsi,%rax,8)
        addq    $1, %rax
        cmpq    %rcx, %rax
        jb      .Ltail

.Lvec_setup:
        subq    %rax, %rdi              /* remaining = multiple of 8 */
        je      .Ldone

        /* ---- vector body: 8 doubles per iteration ---- */
.Lvec:
        vmovupd (%rsi,%rax,8),    %ymm1
        vmovupd 32(%rsi,%rax,8),  %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm1,   (%rsi,%rax,8)
        vmovupd %ymm2, 32(%rsi,%rax,8)
        addq    $8, %rax
        subq    $8, %rdi
        jnz     .Lvec

.Ldone:
        vzeroupper                      /* avoid AVX-SSE penalties in caller */
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
