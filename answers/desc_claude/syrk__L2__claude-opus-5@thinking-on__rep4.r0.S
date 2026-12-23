/* void syrk(long n, long m, double alpha, double beta,
             double *C, const double *A)
 * rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
 *
 * C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]   for j <= i
 *
 * Register allocation (main body):
 *   rdi = n*8 (row stride of C, and outer loop bound in bytes)
 *   rsi = (m & ~3)*8   (byte limit of the vectorized k loop)
 *   r12 = m*8          (row stride of A)
 *   rcx = A base
 *   rdx = &C[i][0]
 *   r9  = &A[i][0]
 *   r8  = i*8
 *   r10 = j*8
 *   rbx,r13,r14,r15 = &A[j+0..3][0]
 *   rbp = k*8
 *   rax = scratch
 *   ymm15 = alpha (broadcast), ymm14 = beta (broadcast)
 */
    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Lret

    vbroadcastsd %xmm0, %ymm15          /* alpha in all lanes */
    vbroadcastsd %xmm1, %ymm14          /* beta  in all lanes */

    mov     %r12, %r12                  /* (no-op, keeps assembler happy) */
    mov     %rsi, %r12
    shl     $3, %r12                    /* r12 = m*8 */
    and     $-4, %rsi
    shl     $3, %rsi                    /* rsi = (m & ~3)*8 */
    shl     $3, %rdi                    /* rdi = n*8 */

    mov     %rcx, %r9                   /* r9 = &A[0][0] */
    xor     %r8d, %r8d                  /* i*8 = 0 */

/* ------------------------------ outer loop over i ------------------------ */
.Louter:
    mov     %rcx, %rbx                  /* &A[0][0] -> Aj for j = 0 */
    xor     %r10d, %r10d                /* j*8 = 0 */

/* -------- blocked part: four j at a time, requires (j+3) <= i ----------- */
.Lj4chk:
    lea     24(%r10), %rax              /* (j+3)*8 */
    cmp     %r8, %rax
    ja      .Lj1chk                     /* not enough room below diagonal */

    lea     (%rbx,%r12), %r13           /* &A[j+1][0] */
    lea     (%r13,%r12), %r14           /* &A[j+2][0] */
    lea     (%r14,%r12), %r15           /* &A[j+3][0] */

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xor     %ebp, %ebp
    test    %rsi, %rsi
    jz      .Lk4done
.Lk4loop:
    vmovupd (%r9,%rbp), %ymm4           /* A[i][k..k+3] */
    vmulpd  (%rbx,%rbp), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  (%r13,%rbp), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmulpd  (%r14,%rbp), %ymm4, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  (%r15,%rbp), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    add     $32, %rbp
    cmp     %rsi, %rbp
    jb      .Lk4loop
.Lk4done:
    /* horizontal reduction: ymm6 = [sum0, sum1, sum2, sum3] */
    vhaddpd %ymm1, %ymm0, %ymm4         /* [a01, b01, a23, b23] */
    vhaddpd %ymm3, %ymm2, %ymm5         /* [c01, d01, c23, d23] */
    vperm2f128 $0x20, %ymm5, %ymm4, %ymm6   /* [a01, b01, c01, d01] */
    vperm2f128 $0x31, %ymm5, %ymm4, %ymm7   /* [a23, b23, c23, d23] */
    vaddpd  %ymm7, %ymm6, %ymm6

    /* leftover k (m mod 4) handled with scalar accumulators */
    cmp     %r12, %rbp
    jae     .Lk4tail_done
    vxorpd  %xmm8,  %xmm8,  %xmm8
    vxorpd  %xmm9,  %xmm9,  %xmm9
    vxorpd  %xmm10, %xmm10, %xmm10
    vxorpd  %xmm11, %xmm11, %xmm11
.Lk4tail:
    vmovsd  (%r9,%rbp), %xmm4
    vmulsd  (%rbx,%rbp), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm8, %xmm8
    vmulsd  (%r13,%rbp), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm9, %xmm9
    vmulsd  (%r14,%rbp), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm10, %xmm10
    vmulsd  (%r15,%rbp), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm11, %xmm11
    add     $8, %rbp
    cmp     %r12, %rbp
    jb      .Lk4tail
    vunpcklpd %xmm9,  %xmm8,  %xmm4     /* [s0, s1] */
    vunpcklpd %xmm11, %xmm10, %xmm5     /* [s2, s3] */
    vinsertf128 $1, %xmm5, %ymm4, %ymm4 /* [s0, s1, s2, s3] */
    vaddpd  %ymm4, %ymm6, %ymm6
.Lk4tail_done:
    /* C[i][j..j+3] = beta*C[i][j..j+3] + alpha*dot */
    vmulpd  %ymm15, %ymm6, %ymm6
    vmovupd (%rdx,%r10), %ymm7
    vmulpd  %ymm14, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%rdx,%r10)

    add     $32, %r10                   /* j += 4 */
    lea     (%rbx,%r12,4), %rbx         /* Aj += 4*m*8 */
    jmp     .Lj4chk

/* -------- scalar part: remaining j, up to and including the diagonal ---- */
.Lj1chk:
    cmp     %r8, %r10
    ja      .Ljdone                     /* j > i : row finished */

    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %ebp, %ebp
    test    %rsi, %rsi
    jz      .Ls4done
.Ls4:
    vmovupd (%r9,%rbp), %ymm4
    vmulpd  (%rbx,%rbp), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    add     $32, %rbp
    cmp     %rsi, %rbp
    jb      .Ls4
.Ls4done:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0         /* xmm0[0] = dot so far */
.Ls1:
    cmp     %r12, %rbp
    jae     .Ls1done
    vmovsd  (%r9,%rbp), %xmm4
    vmulsd  (%rbx,%rbp), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    add     $8, %rbp
    jmp     .Ls1
.Ls1done:
    vmulsd  %xmm15, %xmm0, %xmm0        /* alpha*dot */
    vmovsd  (%rdx,%r10), %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4        /* beta*C */
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r10)

    add     $8, %r10                    /* j += 1 */
    add     %r12, %rbx                  /* Aj += m*8 */
    jmp     .Lj1chk

.Ljdone:
    add     %r12, %r9                   /* &A[i][0] += m*8 */
    add     %rdi, %rdx                  /* &C[i][0] += n*8 */
    add     $8, %r8                     /* i += 1 */
    cmp     %rdi, %r8
    jb      .Louter

.Lret:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
