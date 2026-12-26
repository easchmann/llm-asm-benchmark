/*
 * void scal(long n, double a, double *x)
 *
 *   rdi = n    (n >= 1)
 *   xmm0 = a
 *   rsi = x    (array of n doubles, updated in place)
 *
 * Computes x[i] *= a for i = 0..n-1.
 * Uses AVX (256-bit, 4 doubles per vector). No AVX-512, no calls.
 */

    .text
    .globl  scal
    .type   scal, @function

scal:
    vbroadcastsd    %xmm0, %ymm1        /* ymm1 = {a, a, a, a}      */

    /* Main loop: 8 doubles (2 ymm registers) per iteration.       */
    movq            %rdi, %rdx
    andq            $-8, %rdx           /* rdx = n rounded down to multiple of 8 */
    xorl            %eax, %eax          /* i = 0                    */
    jmp             .Lcond8

.Lloop8:
    vmovupd         (%rsi,%rax,8), %ymm2
    vmovupd         32(%rsi,%rax,8), %ymm3
    vmulpd          %ymm1, %ymm2, %ymm2
    vmulpd          %ymm1, %ymm3, %ymm3
    vmovupd         %ymm2, (%rsi,%rax,8)
    vmovupd         %ymm3, 32(%rsi,%rax,8)
    addq            $8, %rax
.Lcond8:
    cmpq            %rdx, %rax
    jb              .Lloop8

    /* One more vector step if at least 4 elements remain.         */
    leaq            4(%rax), %rcx
    cmpq            %rdi, %rcx
    ja              .Ltail
    vmovupd         (%rsi,%rax,8), %ymm2
    vmulpd          %ymm1, %ymm2, %ymm2
    vmovupd         %ymm2, (%rsi,%rax,8)
    addq            $4, %rax

    /* Scalar remainder: 0..3 elements.                            */
.Ltail:
    cmpq            %rdi, %rax
    jae             .Ldone
.Lscalar:
    vmovsd          (%rsi,%rax,8), %xmm2
    vmulsd          %xmm0, %xmm2, %xmm2
    vmovsd          %xmm2, (%rsi,%rax,8)
    addq            $1, %rax
    cmpq            %rdi, %rax
    jb              .Lscalar

.Ldone:
    vzeroupper                          /* avoid AVX/SSE transition penalty */
    ret

    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
