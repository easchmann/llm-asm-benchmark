/*
 * gesummv: y = alpha*A*x + beta*B*x
 *
 *   void gesummv(long n, double alpha, double beta,
 *                const double *A, const double *B,
 *                double *tmp, const double *x, double *y);
 *
 * Per row i:
 *   dotA = sum_j A[i*n+j]*x[j]        -> tmp[i] = dotA
 *   dotB = sum_j B[i*n+j]*x[j]
 *   y[i] = alpha*dotA + beta*dotB
 *
 * Inner loops are vectorized with AVX (4 doubles per iteration);
 * the n%4 remainder is handled with a scalar loop. Only SSE2/AVX
 * instructions are used (no AVX-512, no FMA). GNU as, AT&T syntax,
 * System V AMD64 ABI.
 */

    .text
    .globl  gesummv
    .type   gesummv, @function
    .p2align 4

gesummv:
    /* callee-saved registers used */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* SysV args: rdi=n, xmm0=alpha, xmm1=beta,
       rsi=A, rdx=B, rcx=tmp, r8=x, r9=y */
    mov     %rdi, %r13              /* n                       */
    mov     %rdi, %r14
    shl     $3, %r14                /* n*8 = bytes per row     */
    mov     %rsi, %r15              /* A current row base      */
    mov     %rdx, %r12              /* B current row base      */
    mov     %r8,  %rbx              /* x                       */
    mov     %r9,  %rbp              /* y (advance 8 per row)   */
    mov     %rcx, %r10              /* tmp (advance 8 per row) */
    mov     %rdi, %r11              /* row counter             */
    vmovapd %xmm0, %xmm8            /* alpha                   */
    vmovapd %xmm1, %xmm9            /* beta                    */

    test    %r11, %r11
    jz      .Ldone                  /* defensive (n >= 1 per spec) */

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     /* 4-lane accumulator for A row */
    vxorpd  %ymm3, %ymm3, %ymm3     /* 4-lane accumulator for B row */
    vxorpd  %xmm6, %xmm6, %xmm6     /* scalar accumulator A (tail)  */
    vxorpd  %xmm7, %xmm7, %xmm7     /* scalar accumulator B (tail)  */

    mov     %r15, %rdi              /* pa: current A row        */
    mov     %r12, %r8               /* pb: current B row        */
    mov     %rbx, %rsi              /* px: x                    */
    mov     %r13, %rcx
    shr     $2, %rcx                /* number of full 4-blocks  */
    jz      .Ltail

.Linner:
    vmovupd (%rdi), %ymm0           /* A[i][j..j+3] */
    vmovupd (%r8),  %ymm1           /* B[i][j..j+3] */
    vmovupd (%rsi), %ymm4           /* x[j..j+3]    */
    vmulpd  %ymm4, %ymm0, %ymm0     /* A block * x block   */
    vmulpd  %ymm4, %ymm1, %ymm1     /* B block * x block   */
    vaddpd  %ymm0, %ymm2, %ymm2     /* accA += ...         */
    vaddpd  %ymm1, %ymm3, %ymm3     /* accB += ...         */
    add     $32, %rdi
    add     $32, %r8
    add     $32, %rsi
    dec     %rcx
    jnz     .Linner

.Ltail:
    mov     %r13, %rax
    and     $3, %rax                /* 0..3 remaining elements */
    jz      .Lreduce

.Ltail_loop:
    vmovsd  (%rdi), %xmm4
    vmulsd  (%rsi), %xmm4, %xmm4    /* A[i][j] * x[j] */
    vmovsd  (%r8),  %xmm5
    vmulsd  (%rsi), %xmm5, %xmm5    /* B[i][j] * x[j] */
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm7, %xmm7
    add     $8, %rdi
    add     $8, %r8
    add     $8, %rsi
    dec     %rax
    jnz     .Ltail_loop

.Lreduce:
    /* horizontal sum of accA (4 lanes) */
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0     /* lane pair sums: [a0+a2, a1+a3] */
    vhaddpd %xmm0, %xmm0, %xmm0     /* full sum in low lane          */
    vaddsd  %xmm6, %xmm0, %xmm0     /* + scalar tail  -> dotA        */

    /* horizontal sum of accB (4 lanes) */
    vextractf128 $1, %ymm3, %xmm1
    vaddpd  %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm7, %xmm1, %xmm1     /* + scalar tail  -> dotB        */

    vmovsd  %xmm0, (%r10)           /* tmp[i] = (A*x)[i] */
    vmulpd  %xmm8, %xmm0, %xmm0     /* alpha * dotA      */
    vmulpd  %xmm9, %xmm1, %xmm1     /* beta  * dotB      */
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp)           /* y[i]              */

    add     $8, %r10
    add     $8, %rbp
    add     %r14, %r15              /* advance to next A row */
    add     %r14, %r12              /* advance to next B row */
    dec     %r11
    jnz     .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
