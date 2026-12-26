/* void bicg(long m, long n, const double *A, double *s, double *q,
             const double *p, const double *r)
 *
 * Computes:
 *   s = A^T * r    (s has m elements)
 *   q = A   * p    (q has n elements)
 *
 * A is n x m row-major. AVX (no AVX-512), GNU/AT&T syntax, SysV ABI.
 */
    .text
    .globl bicg
    .type  bicg, @function
    .p2align 4
bicg:
    /* Register map (SysV):
     * rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
     * 8(%rsp) at entry = r  (loaded into r10)
     * r14 = current row pointer of A
     * r12 = m & ~3, r13 = n & ~3  (vector loop trip counts)
     * rbx = row index i, r15 = inner index j
     * ymm0 = zero, ymm1 = dot accumulator, ymm2 = data temp,
     * ymm3/xmm3 = scalar tail accumulator, ymm6 = broadcast r[i]
     */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov 48(%rsp), %r10              /* r vector pointer (1 stack arg) */

    /* trip counts for 4-wide vector loops */
    mov %rdi, %rax
    and $-4, %rax
    mov %rax, %r12                  /* m & ~3 */
    mov %rsi, %rax
    and $-4, %rax
    mov %rax, %r13                  /* n & ~3 */

    vxorps %xmm0, %xmm0, %xmm0      /* ymm0 = 0 */

    /* ---- zero s (m doubles at rcx) ---- */
    xor %ebx, %ebx
.Lzs_vec:
    cmp %r12, %rbx
    jae .Lzs_tail
    vmovups %ymm0, (%rcx,%rbx,8)
    add $4, %rbx
    jmp .Lzs_vec
.Lzs_tail:
    cmp %rdi, %rbx
    jae .Lzs_done
    vmovsd %xmm0, (%rcx,%rbx,8)
    inc %rbx
    jmp .Lzs_tail
.Lzs_done:

    /* ---- zero q (n doubles at r8) ---- */
    xor %ebx, %ebx
.Lzq_vec:
    cmp %r13, %rbx
    jae .Lzq_tail
    vmovups %ymm0, (%r8,%rbx,8)
    add $4, %rbx
    jmp .Lzq_vec
.Lzq_tail:
    cmp %rsi, %rbx
    jae .Lzq_done
    vmovsd %xmm0, (%r8,%rbx,8)
    inc %rbx
    jmp .Lzq_tail
.Lzq_done:

    /* ---- main loop over rows i = 0 .. n-1 ---- */
    xor %ebx, %ebx                  /* i = 0 */
    mov %rdx, %r14                  /* r14 -> row 0 of A */
.Lrow_check:
    cmp %rsi, %rbx
    jae .Ldone
    /* --- q[i] = dot(row, p) --- */
    vxorpd %ymm1, %ymm1, %ymm1
    xor %r15, %r15                  /* j = 0 */
.Ldot_vec:
    cmp %r12, %r15
    jae .Ldot_tail
    vmovupd (%r14,%r15,8), %ymm2
    vmulpd  (%r9,%r15,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add $4, %r15
    jmp .Ldot_vec
.Ldot_tail:
    vxorpd %xmm3, %xmm3, %xmm3
.Ldot_scal:
    cmp %rdi, %r15
    jae .Ldot_hsum
    vmovsd (%r14,%r15,8), %xmm2
    vmulsd (%r9,%r15,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm3, %xmm3
    inc %r15
    jmp .Ldot_scal
.Ldot_hsum:
    /* horizontal sum of ymm1, then add scalar tail sum */
    vextractf128 $1, %ymm1, %xmm4
    vaddpd    %xmm4, %xmm1, %xmm1   /* lane-pairwise add */
    vunpckhpd %xmm1, %xmm1, %xmm4   /* xmm4 = high lane */
    vaddsd    %xmm4, %xmm1, %xmm1   /* total */
    vaddsd    %xmm3, %xmm1, %xmm1
    vmovsd    %xmm1, (%r8,%rbx,8)   /* q[i] */

    /* --- s[j] += r[i] * row[j]  (axpy) --- */
    vbroadcastsd (%r10,%rbx,8), %ymm6
    xor %r15, %r15                  /* j = 0 */
.Laxpy_vec:
    cmp %r12, %r15
    jae .Laxpy_tail
    vmovupd (%r14,%r15,8), %ymm2
    vmulpd  %ymm6, %ymm2, %ymm2
    vaddpd  (%rcx,%r15,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%r15,8)
    add $4, %r15
    jmp .Laxpy_vec
.Laxpy_tail:
    cmp %rdi, %r15
    jae .Laxpy_next
    vmovsd (%r14,%r15,8), %xmm2
    vmulsd %xmm6, %xmm2, %xmm2
    vaddsd (%rcx,%r15,8), %xmm2, %xmm2
    vmovsd %xmm2, (%rcx,%r15,8)
    inc %r15
    jmp .Laxpy_tail
.Laxpy_next:
    lea (%r14,%rdi,8), %r14         /* advance to next row */
    inc %rbx
    jmp .Lrow_check

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.Lend_bicg:
    .size bicg, .Lend_bicg - bicg
