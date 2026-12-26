/* axpy: y[i] = a*x[i] + y[i]  for i = 0 .. n-1
 *
 * System V AMD64 ABI arguments:
 *   rdi   = n   (long)
 *   xmm0  = a   (double)
 *   rsi   = x   (const double *)
 *   rdx   = y   (double *)      (input + output)
 *
 * Vectorized with AVX/AVX2 (4 doubles per ymm), with 128-bit and
 * scalar tails.  No callee-saved registers are touched, no calls.
 */

        .text
        .globl  axpy
        .type   axpy, @function
        .p2align 4
axpy:
        /* broadcast a into all 4 double lanes of ymm1
         * (low xmm lane then holds {a, a} for the 128-bit tail) */
        vbroadcastsd %xmm0, %ymm1

        cmpq    $4, %rdi
        jl      .Llt4

        .p2align 4
.Lloop4:                        /* 4 doubles per iteration (256-bit) */
        vmovupd  (%rsi), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm2
        vaddpd   (%rdx), %ymm2, %ymm2
        vmovupd  %ymm2, (%rdx)
        addq     $32, %rsi
        addq     $32, %rdx
        subq     $4, %rdi
        cmpq     $4, %rdi
        jge      .Lloop4

.Llt4:
        cmpq    $2, %rdi
        jl      .Llt2

        .p2align 4
.Lloop2:                        /* 2 doubles per iteration (128-bit) */
        vmovupd  (%rsi), %xmm2
        vmulpd   %xmm1, %xmm2, %xmm2
        vaddpd   (%rdx), %xmm2, %xmm2
        vmovupd  %xmm2, (%rdx)
        addq     $16, %rsi
        addq     $16, %rdx
        subq     $2, %rdi
        cmpq     $2, %rdi
        jge      .Lloop2

.Llt2:
        testq    %rdi, %rdi
        jle      .Ldone

.Lloop1:                        /* scalar tail: at most 1 iteration if n>=1,
                                 * kept general in case n == 0 somehow */
        vmovsd   (%rsi), %xmm2
        vmulsd   %xmm1, %xmm2, %xmm2
        vaddsd   (%rdx), %xmm2, %xmm2
        vmovsd   %xmm2, (%rdx)
        addq     $8, %rsi
        addq     $8, %rdx
        decq     %rdi
        jnz      .Lloop1

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
