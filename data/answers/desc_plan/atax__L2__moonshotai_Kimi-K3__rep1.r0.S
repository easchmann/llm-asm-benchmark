/* atax: y = A^T (A x)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * System V AMD64 arguments:
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Strategy: zero y once, then for each row j:
 *   t = dot(A[j][:], x);  tmp[j] = t;  y[:] += t * A[j][:]
 * Both inner loops walk the row contiguously and vectorize along k
 * (4 doubles per ymm). Scalar VEX tails handle n % 4.  Only unaligned
 * encodings (vmovupd/vmovsd); no AVX-512, no FMA.
 */
    .text
    .globl  atax
    .type   atax, @function
atax:
    pushq   %rbx
    pushq   %r12

    movq    %rsi, %rbx
    shlq    $3, %rbx                /* rbx = row stride = 8*n bytes        */
    movq    %rsi, %r12
    andq    $-4, %r12               /* r12 = n4 = n & ~3 (vector count)    */

    vxorpd  %ymm4, %ymm4, %ymm4     /* zero constant                       */

    /* -------- Phase 0: y[0..n) = 0 -------- */
    xorl    %eax, %eax              /* k = 0                               */
.Lzero_vec:
    cmpq    %r12, %rax
    jae     .Lzero_tail
    vmovupd %ymm4, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmpq    %rsi, %rax
    jae     .Lzero_done
    vmovsd  %xmm4, (%r8,%rax,8)
    addq    $1, %rax
    jmp     .Lzero_tail
.Lzero_done:

    xorl    %r10d, %r10d            /* j = 0                               */
    movq    %rdx, %r11              /* r11 = &A[0][0]                      */

    /* -------- Outer loop over rows j = 0..m-1 -------- */
.Lrow_loop:
    cmpq    %rdi, %r10
    jae     .Lepilogue

    /* -------- Step A: t = dot(row j, x) -------- */
    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator                         */
    xorl    %eax, %eax              /* k = 0                               */
.Ldot_vec:
    cmpq    %r12, %rax
    jae     .Ldot_reduce
    vmovupd (%r11,%rax,8), %ymm1    /* A[j][k..k+3]                        */
    vmovupd (%rcx,%rax,8), %ymm2    /* x[k..k+3]                           */
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Ldot_vec
.Ldot_reduce:
    /* horizontal sum of ymm0 -> scalar in low lane of xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     /* low lane = partial t                */
.Ldot_tail:
    cmpq    %rsi, %rax
    jae     .Ldot_done
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    jmp     .Ldot_tail
.Ldot_done:
    vmovsd  %xmm0, (%r9,%r10,8)     /* tmp[j] = t                          */
    vbroadcastsd (%r9,%r10,8), %ymm5 /* all lanes = t; low lane xmm5 = t   */

    /* -------- Step B: y[k] += t * A[j][k] -------- */
    xorl    %eax, %eax              /* k = 0                               */
.Laxpy_vec:
    cmpq    %r12, %rax
    jae     .Laxpy_tail
    vmovupd (%r11,%rax,8), %ymm6    /* A[j][k..k+3]                        */
    vmovupd (%r8,%rax,8), %ymm7     /* y[k..k+3]                           */
    vmulpd  %ymm5, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Laxpy_vec
.Laxpy_tail:
    cmpq    %rsi, %rax
    jae     .Laxpy_done
    vmovsd  (%r11,%rax,8), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  (%r8,%rax,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%r8,%rax,8)
    addq    $1, %rax
    jmp     .Laxpy_tail
.Laxpy_done:

    addq    $1, %r10                /* j++                                 */
    addq    %rbx, %r11              /* row pointer += 8*n                  */
    jmp     .Lrow_loop

.Lepilogue:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
