/* void scal(long n, double a, double *x)
 *
 * x[i] <- a * x[i] for i = 0 .. n-1
 *
 * System V AMD64 ABI:
 *   rdi = n (long), xmm0 = a (double), rsi = x (double *)
 *
 * Uses AVX/AVX2 (VEX-encoded) only. No AVX-512. No calls.
 */

        .text
        .globl  scal
        .type   scal, @function

scal:
        testq   %rdi, %rdi
        jle     .Ldone                  /* n <= 0: nothing to do */

        vbroadcastsd %xmm0, %ymm1       /* ymm1 = {a, a, a, a}; xmm0 kept for scalar tail */
        xorl    %eax, %eax              /* rax = i (element index) */

        /* Main loop: 16 doubles per iteration (4 x ymm) */
        movq    %rdi, %rcx
        andq    $-16, %rcx              /* rcx = n rounded down to multiple of 16 */
.Lloop16:
        cmpq    %rcx, %rax
        jae     .Lafter16
        vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
        vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
        vmulpd  64(%rsi,%rax,8), %ymm1, %ymm4
        vmulpd  96(%rsi,%rax,8), %ymm1, %ymm5
        vmovupd %ymm2, (%rsi,%rax,8)
        vmovupd %ymm3, 32(%rsi,%rax,8)
        vmovupd %ymm4, 64(%rsi,%rax,8)
        vmovupd %ymm5, 96(%rsi,%rax,8)
        addq    $16, %rax
        jmp     .Lloop16
.Lafter16:

        /* Second loop: 4 doubles per iteration (1 x ymm) */
        movq    %rdi, %rcx
        andq    $-4, %rcx               /* rcx = n rounded down to multiple of 4 */
.Lloop4:
        cmpq    %rcx, %rax
        jae     .Lafter4
        vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
        vmovupd %ymm2, (%rsi,%rax,8)
        addq    $4, %rax
        jmp     .Lloop4
.Lafter4:

        /* Scalar tail: remaining 0..3 elements */
.Ltail:
        cmpq    %rdi, %rax
        jae     .Lend
        vmovsd  (%rsi,%rax,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi,%rax,8)
        incq    %rax
        jmp     .Ltail

.Lend:
        vzeroupper                      /* avoid AVX/SSE transition penalties */
.Ldone:
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
