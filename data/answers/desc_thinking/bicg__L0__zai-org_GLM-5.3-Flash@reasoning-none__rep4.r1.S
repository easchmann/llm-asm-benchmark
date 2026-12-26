/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * System V AMD64 args:  m=%rdi  n=%rsi  A=%rdx  s=%rcx  q=%r8  p=%r9
 *                       r = 8(%rsp) at entry (7th argument on the stack)
 *
 * Computes:
 *   for j = 0..m-1:  s[j] = 0.0
 *   for i = 0..n-1:
 *     q[i] = 0.0
 *     for j = 0..m-1:
 *       s[j] += r[i] * A[i*m + j]
 *       q[i] += A[i*m + j] * p[j]
 *
 * Strategy:
 *  - s[] is zeroed with vector stores.
 *  - Per row i, r[i] is broadcast, and the s[] update is done with 4-wide
 *    AVX (one vmulpd + one vaddpd per element, exactly the two-rounding
 *    sequence the C code performs, so results are bit-identical).
 *  - q[i] is accumulated strictly in the sequential j order of the C loop:
 *    the 4 products of a chunk are produced by a single vmulpd and then
 *    added one at a time with vaddsd (t0, then t1, then t2, then t3), so
 *    the accumulation order matches the scalar reference exactly.
 *  - A leftover 4-lane chunk plus the scalar tail (m % 4 elements) are
 *    handled with scalar SSE2 ops.
 *
 * All callee-saved registers (rbx, rbp, r12, r13, r14, r15) are saved before
 * any of them is modified; the stack argument is read only after the pushes.
 */
    .text
    .globl  bicg
    .type   bicg, @function
    .p2align 4
bicg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     56(%rsp), %r14          /* %r14 = r (7th arg, now 8 + 6*8 above %rsp) */
    mov     %rdi, %r15              /* %r15 = m                                   */
    mov     %rdi, %rbp
    and     $-4, %rbp               /* %rbp = mv4 = m & ~3 (vector part of a row) */
    mov     %rcx, %rbx              /* %rbx = s                                   */
    mov     %r8,  %r12              /* %r12 = q write cursor                      */
    mov     %r9,  %r13              /* %r13 = p                                   */
    /* %rsi = n (rows remaining), %rdx = A (current row pointer)               */

    /* ------------------------- s[0..m-1] = 0.0 -------------------------- */
    vxorpd  %ymm3, %ymm3, %ymm3
    xor     %eax, %eax
    cmp     %rbp, %rax
    jae     .Lzero_tail
.Lzero_vec:
    vmovupd %ymm3, (%rbx,%rax,8)
    add     $4, %rax
    cmp     %rbp, %rax
    jb      .Lzero_vec
.Lzero_tail:
    cmp     %r15, %rax
    jae     .Lzero_done
    vmovsd  %xmm3, (%rbx,%rax,8)
    inc     %rax
    jmp     .Lzero_tail
.Lzero_done:

    /* ------------------------- main loop over rows ---------------------- */
    .p2align 4
.Lrow_loop:
    vbroadcastsd (%r14), %ymm1      /* ymm1 = { r[i], r[i], r[i], r[i] }    */
    add     $8, %r14

    vxorpd  %ymm0, %ymm0, %ymm0     /* q[i] accumulator (low lane is used)  */

    xor     %eax, %eax              /* j = 0                                */
    cmp     %rbp, %rax
    jae     .Lscalar_tail

    .p2align 4
.Lvec_loop:                         /* process 4 doubles of the row         */
    vmovupd (%rdx,%rax,8), %ymm2    /* A[i*m + j .. j+3]                    */
    vmulpd  %ymm1, %ymm2, %ymm4     /* r[i] * A[j..]                        */
    vmovupd (%rbx,%rax,8), %ymm5    /* s[j..]                               */
    vaddpd  %ymm4, %ymm5, %ymm5     /* s[j..] += r[i]*A[j..]                */
    vmovupd %ymm5,  (%rbx,%rax,8)
    vmovupd (%r13,%rax,8), %ymm7    /* p[j..]                               */
    vmulpd  %ymm7, %ymm2, %ymm7     /* t0..t3 = A[j..] * p[j..]             */
    vextractf128 $1, %ymm7, %xmm8   /* xmm8 = [t2, t3]                      */
    vaddsd  %xmm7, %xmm0, %xmm0     /* q += t0                              */
    vpermilpd $1, %xmm7, %xmm9      /* xmm9 = [t1, t0]                      */
    vaddsd  %xmm9, %xmm0, %xmm0     /* q += t1                              */
    vaddsd  %xmm8, %xmm0, %xmm0     /* q += t2                              */
    vpermilpd $1, %xmm8, %xmm9      /* xmm9 = [t3, t2]                      */
    vaddsd  %xmm9, %xmm0, %xmm0     /* q += t3                              */
    add     $4, %rax
    cmp     %rbp, %rax
    jb      .Lvec_loop

.Lscalar_tail:                      /* j in [m & ~3, m), scalar             */
    cmp     %r15, %rax
    jae     .Lstore_q
.Ltail_loop:
    vmovsd  (%rdx,%rax,8), %xmm2    /* A[i*m + j]                           */
    vmulsd  %xmm1, %xmm2, %xmm4     /* r[i] * A[..]                         */
    vmovsd  (%rbx,%rax,8), %xmm5    /* s[j]                                 */
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5,  (%rbx,%rax,8)
    vmovsd  (%r13,%rax,8), %xmm6    /* p[j]                                 */
    vmulsd  %xmm6, %xmm2, %xmm2     /* A[..] * p[j]                         */
    vaddsd  %xmm2, %xmm0, %xmm0     /* q[i] +=                              */
    inc     %rax
    cmp     %r15, %rax
    jb      .Ltail_loop

.Lstore_q:
    vmovsd  %xmm0, (%r12)           /* q[i] = accumulated sum               */
    add     $8, %r12
    lea     (%rdx,%r15,8), %rdx     /* advance A to the next row            */
    dec     %rsi
    jnz     .Lrow_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
