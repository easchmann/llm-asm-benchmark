/*
 * gesummv(n, alpha, beta, A, B, tmp, x, y)
 *
 * System V AMD64 ABI register map:
 *   rdi        = n        (long)
 *   xmm0       = alpha    (double)
 *   xmm1       = beta     (double)
 *   rsi        = A        (n x n, row major)
 *   rdx        = B        (n x n, row major)
 *   rcx        = tmp      (n doubles)
 *   r8         = x        (n doubles)
 *   r9         = y        (n doubles, output only)
 *
 * For each row i:
 *   tmp[i] = sum_j A[i][j] * x[j]
 *   y[i]   = alpha * tmp[i] + beta * (sum_j B[i][j] * x[j])
 *
 * Both dot products of a row are evaluated in a single pass over x
 * (4 doubles per step with AVX, plus an exact-in-bounds scalar tail).
 *
 * GNU as, AT&T syntax, AVX/AVX2 (no AVX-512), no external calls.
 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* persistent state ---------------------------------------------
           r12 = n                r13 = A[i] pointer (running)
           r14 = B[i] pointer     r15 = tmp pointer    (running)
           rbx = x base           rbp = y pointer      (running)
           rdx = 8*n (row stride) r10 = rows remaining
           xmm0 = alpha, xmm1 = beta (never modified)
         --------------------------------------------------------------- */
        movq    %rdi, %r12                  /* n          */
        movq    %rsi, %r13                  /* A          */
        movq    %rdx, %r14                  /* B          */
        movq    %rcx, %r15                  /* tmp        */
        movq    %r8,  %rbx                  /* x          */
        movq    %r9,  %rbp                  /* y          */

        movq    %r12, %rdx
        shlq    $3, %rdx                    /* row stride in bytes */
        movq    %r12, %r10                  /* row counter         */

        testq   %r12, %r12
        jz      .Ldone

        .p2align 4
.Lrow:
        movq    %r13, %rsi                  /* &A[i][0]   */
        movq    %r14, %rdi                  /* &B[i][0]   */
        movq    %rbx, %rax                  /* &x[0]      */

        vxorpd  %ymm2, %ymm2, %ymm2         /* A-row accum */
        vxorpd  %ymm3, %ymm3, %ymm3         /* B-row accum */
        vxorpd  %ymm7, %ymm7, %ymm7         /* A tail acc  */
        vxorpd  %ymm8, %ymm8, %ymm8         /* B tail acc  */

        movq    %r12, %rcx
        movq    %rcx, %r11
        andq    $3, %r11                    /* scalar tail count    */
        shrq    $2, %rcx                    /* vector step count    */
        je      .Ltail

        .p2align 4
.Lvec:
        vmovupd (%rax), %ymm6               /* x[j..j+3]           */
        vmovupd (%rsi), %ymm4               /* A[i][j..j+3]        */
        vmovupd (%rdi), %ymm5               /* B[i][j..j+3]        */
        vmulpd  %ymm6, %ymm4, %ymm4
        vmulpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $32, %rsi
        addq    $32, %rdi
        addq    $32, %rax
        decq    %rcx
        jnz     .Lvec

.Ltail:
        testq   %r11, %r11
        je      .Lreduce
.Lscal:
        vmovsd  (%rax), %xmm6               /* x[j]                */
        vmovsd  (%rsi), %xmm4
        vmulsd  %xmm6, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm7, %xmm7
        vmovsd  (%rdi), %xmm5
        vmulsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm8, %xmm8
        addq    $8, %rsi
        addq    $8, %rdi
        addq    $8, %rax
        decq    %r11
        jnz     .Lscal

.Lreduce:
        /* horizontal sum of ymm2 -> xmm2, add tail accumulator */
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2         /* (s0+s2, s1+s3)      */
        vunpckhpd %xmm2, %xmm2, %xmm5       /* xmm5[0] = s1+s3     */
        vaddsd  %xmm5, %xmm2, %xmm2
        vaddsd  %xmm7, %xmm2, %xmm2         /* sum_j A[i][j]*x[j]  */

        /* horizontal sum of ymm3 -> xmm3, add tail accumulator */
        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        vaddsd  %xmm8, %xmm3, %xmm3         /* sum_j B[i][j]*x[j]  */

        vmovsd  %xmm2, (%r15)               /* tmp[i]              */
        vmulsd  %xmm0, %xmm2, %xmm2         /* alpha * tmp[i]      */
        vmulsd  %xmm1, %xmm3, %xmm3         /* beta  * (B row dot) */
        vaddsd  %xmm3, %xmm2, %xmm2         /* y[i]                */
        vmovsd  %xmm2, (%rbp)

        addq    %rdx, %r13                  /* next A row          */
        addq    %rdx, %r14                  /* next B row          */
        addq    $8, %r15                    /* next tmp element    */
        addq    $8, %rbp                    /* next y element      */
        decq    %r10
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
