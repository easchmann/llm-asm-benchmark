/* void bicg(long m, long n, const double *A, double *s, double *q,
             const double *p, const double *r)
 *
 * for (long i = 0; i < m; i++) s[i] = 0.0;
 * for (long i = 0; i < n; i++) {
 *     q[i] = 0.0;
 *     for (long j = 0; j < m; j++) {
 *         s[j] += r[i] * A[i*m + j];
 *         q[i] += A[i*m + j] * p[j];
 *     }
 * }
 *
 * Vectorized with AVX over j (4 doubles per block). The updates of s
 * are independent per element j, so vectorizing over j preserves the
 * per-element accumulation order across i exactly.
 */
    .text
    .globl bicg
    .type  bicg, @function
bicg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx              /* m            */
    movq %rsi, %rbp              /* n            */
    movq %rdx, %r12              /* A            */
    movq %rcx, %r13              /* s            */
    movq %r8,  %r14              /* q (advances) */
    movq %r9,  %r15              /* p            */
    movq 56(%rsp), %r10          /* r (7th arg)  */

    /* ---- zero s[0..m) ---- */
    vpxor  %xmm0, %xmm0, %xmm0
    movq   %r13, %rax
    movq   %rbx, %rcx
.Lzero_blocks:
    cmpq  $4, %rcx
    jb    .Lzero_rem
    vmovupd %ymm0, (%rax)
    addq  $32, %rax
    subq  $4, %rcx
    jmp   .Lzero_blocks
.Lzero_rem:
    testq %rcx, %rcx
    jz    .Lzero_done
    vmovsd  %xmm0, (%rax)
    addq  $8, %rax
    decq  %rcx
    jmp   .Lzero_rem
.Lzero_done:

    /* ---- main loop over rows ---- */
    movq   %r10, %r11            /* current r[i] pointer  */
    movq   %r12, %r8             /* current A pointer (runs contiguously) */

.Lrow_loop:
    vbroadcastsd (%r11), %ymm4   /* ymm4 = r[i] */
    addq   $8, %r11
    vxorpd %ymm3, %ymm3, %ymm3   /* q[i] accumulator (4 partial lanes) */
    movq   %r13, %r9             /* s block pointer (reset each row)   */
    movq   %r15, %rdx            /* p block pointer (reset each row)   */
    movq   %rbx, %rcx            /* j counter */

.Lblk_loop:
    cmpq  $4, %rcx
    jb    .Lrem_loop

    vmovupd (%r8),  %ymm0        /* A[i*m+j .. +3] */
    vmulpd  %ymm4,  %ymm0, %ymm1 /* r[i] * A */
    vmovupd (%r9),  %ymm2
    vaddpd  %ymm1,  %ymm2, %ymm2
    vmovupd %ymm2,  (%r9)        /* s[j..j+3] += r[i]*A */

    vmovupd (%rdx), %ymm5        /* p[j..j+3] */
    vmulpd  %ymm5,  %ymm0, %ymm1
    vaddpd  %ymm1,  %ymm3, %ymm3 /* q acc += A*p */

    addq  $32, %r8
    addq  $32, %r9
    addq  $32, %rdx
    subq  $4, %rcx
    jmp   .Lblk_loop

.Lrem_loop:
    testq %rcx, %rcx
    jz    .Lq_store
    vmovsd  (%r8),  %xmm0
    vmulsd  %xmm4,  %xmm0, %xmm1
    vmovsd  (%r9),  %xmm2
    vaddsd  %xmm1,  %xmm2, %xmm2
    vmovsd  %xmm2,  (%r9)        /* s[j] += r[i]*A */
    vmovsd  (%rdx), %xmm5
    vmulsd  %xmm5,  %xmm0, %xmm1
    vaddsd  %xmm1,  %xmm3, %xmm3 /* q acc += A*p */
    addq  $8, %r8
    addq  $8, %r9
    addq  $8, %rdx
    decq  %rcx
    jmp   .Lrem_loop

.Lq_store:
    /* horizontal sum of the 4 accumulator lanes into q[i] */
    vextractf128 $1, %ymm3, %xmm0
    vaddpd  %xmm3,  %xmm0, %xmm0
    vhaddpd %xmm0,  %xmm0, %xmm1
    vmovsd  %xmm1,  (%r14)
    addq  $8, %r14
    decq  %rbp
    jnz   .Lrow_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size bicg, .-bicg
