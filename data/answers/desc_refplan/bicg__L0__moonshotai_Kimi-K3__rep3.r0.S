/* bicg: void bicg(long m, long n, const double *A, double *s, double *q,
 *                  const double *p, const double *r)
 *
 * System V AMD64 calling convention:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
 *   r (7th argument) is on the stack at 8(%rsp) on entry.
 *
 * A is an n x m row-major matrix: A[i][j] is at A[i*m + j].
 *
 * Register use:
 *   rdi = m (column count)
 *   rsi = number of rows still to process (counts down from n)
 *   rdx = pointer to current row of A (advances by 8*m per row)
 *   rcx = s (updated in place, base only -- indexed by j)
 *   r9  = p
 *   r8  = q (advances by 8 per row)
 *   r10 = r (advances by 8 per row)
 *   r11 = m & -4  (columns covered by the 4-wide AVX loop)
 *   rax = j (column index)
 *
 *   ymm0 = zero (for clearing s)
 *   ymm2 = dot-product accumulator for q[i]
 *   ymm3 = r[i] broadcast to all lanes
 *   ymm4, ymm5 = temporaries
 *
 * Only caller-saved registers are used; no frame is needed.
 */

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    movq    8(%rsp), %r10            /* load r (7th argument) */

    movq    %rdi, %r11
    andq    $-4, %r11                /* r11 = m & -4: vector-trip count */

    /* ---------------- s[0..m-1] = 0.0 ---------------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax               /* j = 0 */
.Lclear_vec:
    cmpq    %r11, %rax               /* while (j < m & -4) */
    jge     .Lclear_vec_done
    vmovupd %ymm0, (%rcx,%rax,8)     /* s[j..j+3] = 0.0 */
    addq    $4, %rax
    jmp     .Lclear_vec
.Lclear_vec_done:
.Lclear_scalar:
    cmpq    %rdi, %rax               /* while (j < m) */
    jge     .Lclear_done
    vmovsd  %xmm0, (%rcx,%rax,8)     /* s[j] = 0.0 */
    incq    %rax
    jmp     .Lclear_scalar
.Lclear_done:

    /* ---------------- outer loop over rows (n times) ---------------- */
.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2      /* q[i] accumulator = 0.0 */
    vbroadcastsd (%r10), %ymm3       /* ymm3 = { r[i], r[i], r[i], r[i] } */
    xorq    %rax, %rax               /* j = 0 */

    /* ---- vector part: 4 columns per iteration ---- */
.Lrow_vec:
    cmpq    %r11, %rax               /* while (j < m & -4) */
    jge     .Lrow_vec_done
    vmovupd (%rdx,%rax,8), %ymm4     /* ymm4 = A[i][j..j+3] */
    vmulpd  (%r9,%rax,8), %ymm4, %ymm5   /* A[i][j..j+3] * p[j..j+3] */
    vaddpd  %ymm5, %ymm2, %ymm2      /* q-acc += A * p */
    vmulpd  %ymm3, %ymm4, %ymm4      /* A[i][j..j+3] * r[i] */
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4  /* s[j..j+3] + A * r[i] */
    vmovupd %ymm4, (%rcx,%rax,8)     /* store updated s[j..j+3] */
    addq    $4, %rax
    jmp     .Lrow_vec
.Lrow_vec_done:

    /* reduce ymm2 (4 doubles) to one scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm5    /* high 128 bits */
    vaddpd  %xmm5, %xmm2, %xmm2      /* lane0+lane2, lane1+lane3 */
    vunpckhpd %xmm2, %xmm2, %xmm5    /* copy high double down */
    vaddsd  %xmm5, %xmm2, %xmm2      /* final scalar sum in xmm2 */

    /* ---- scalar part: remaining m & 3 columns ---- */
.Lrow_scalar:
    cmpq    %rdi, %rax               /* while (j < m) */
    jge     .Lrow_scalar_done
    vmovsd  (%rdx,%rax,8), %xmm4     /* xmm4 = A[i][j] */
    vmulsd  (%r9,%rax,8), %xmm4, %xmm5   /* A[i][j] * p[j] */
    vaddsd  %xmm5, %xmm2, %xmm2      /* q[i] += A * p */
    vmulsd  %xmm3, %xmm4, %xmm4      /* A[i][j] * r[i] */
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4  /* s[j] + A * r[i] */
    vmovsd  %xmm4, (%rcx,%rax,8)     /* store updated s[j] */
    incq    %rax
    jmp     .Lrow_scalar
.Lrow_scalar_done:

    vmovsd  %xmm2, (%r8)             /* q[i] = dot product */

    leaq    (%rdx,%rdi,8), %rdx      /* A row pointer += m doubles */
    addq    $8, %r8                  /* q++ */
    addq    $8, %r10                 /* r++ */
    decq    %rsi                     /* one more row done */
    jnz     .Lrow

    vzeroupper
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
