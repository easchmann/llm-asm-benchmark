# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes s = A^T r and q = A p, where A is n x m row-major,
# r has n elements, p has m elements, s has m elements, q has n elements.
#
# GNU assembler, AT&T syntax, System V AMD64 calling convention.
# Uses AVX (256-bit) only; no AVX-512, no FMA, no external calls.
#
# Register usage (System V):
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
#   8(%rsp) = r  -> loaded into r10.
#   rdx advances by 8*m bytes per row of A; r10 (r) and r8 (q) by 8 per row.
#   rax = column index j; r11 = m rounded down to a multiple of 4.
#   ymm2 = row/p dot product accumulator, ymm3 = r[i] broadcast,
#   ymm0, ymm1, ymm4, ymm5 = temporaries. All registers used are
#   caller-saved, so nothing needs to be preserved.

    .text
    .globl bicg
    .type  bicg, @function
bicg:
    /* fetch 7th argument (r) from the stack */
    mov     8(%rsp), %r10

    /* r11 = m & -4 : number of columns handled by the vector loops */
    mov     %rdi, %r11
    and     $-4, %r11

    /* --------------------------------------------------------------
       Step 1: zero s (m doubles). s is output-only, contents undefined
       on entry, so it must be cleared before accumulating A^T r.
       Four doubles at a time, then the scalar tail.
       -------------------------------------------------------------- */
    vxorps  %ymm0, %ymm0, %ymm0
    xor     %eax, %eax                /* j = 0 */
.Lclear_vec:
    cmp     %r11, %rax
    jae     .Lclear_tail
    vmovups %ymm0, (%rcx,%rax,8)
    add     $4, %rax
    jmp     .Lclear_vec
.Lclear_tail:
    cmp     %rdi, %rax                /* j < m ? */
    jae     .Lrows
    vmovsd  %xmm0, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lclear_tail

    /* --------------------------------------------------------------
       Step 2: main loop over rows i = 0 .. n-1.
       Per row:
         - dot  = sum_j A[i][j] * p[j]           -> q[i]
         - s[j] += A[i][j] * r[i]  for all j     -> s accumulation
       rdx points to the current row of A, r10 to r[i], r8 to q[i].
       -------------------------------------------------------------- */
.Lrows:
    test    %rsi, %rsi                /* any rows left? */
    jz      .Ldone

    vxorps  %ymm2, %ymm2, %ymm2       /* dot product accumulator */
    vbroadcastsd (%r10), %ymm3        /* ymm3 = r[i] (double) in all lanes */

    /* vector part: j = 0, 4, 8, ... while j + 4 <= m */
    xor     %eax, %eax
.Lvec:
    cmp     %r11, %rax
    jae     .Lreduce
    vmovups (%rdx,%rax,8), %ymm0      /* A[i][j..j+3] */
    vmovups (%r9,%rax,8), %ymm1       /* p[j..j+3] */
    vmulpd  %ymm0, %ymm1, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2       /* dot += A*p */
    vmulpd  %ymm0, %ymm3, %ymm4
    vmovups (%rcx,%rax,8), %ymm5      /* s[j..j+3] */
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovups %ymm5, (%rcx,%rax,8)      /* s[j..j+3] += A*r[i] */
    add     $4, %rax
    jmp     .Lvec

    /* reduce ymm2 (4 partial sums) to a scalar in xmm0 */
.Lreduce:
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0       /* low + high 2-element pair */
    vunpckhpd %xmm0, %xmm0, %xmm1     /* xmm1 = high element of xmm0 */
    vaddsd  %xmm1, %xmm0, %xmm0       /* total */

    /* scalar tail: j = r11 .. m-1 (also covers m < 4 entirely) */
.Ltail:
    cmp     %rdi, %rax
    jae     .Lstore_q
    vmovsd  (%rdx,%rax,8), %xmm1      /* A[i][j] */
    vmulsd  (%r9,%rax,8), %xmm1, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0       /* dot += A*p */
    vmulsd  %xmm3, %xmm1, %xmm4       /* A[i][j] * r[i] */
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)      /* s[j] += A[i][j]*r[i] */
    inc     %rax
    jmp     .Ltail

.Lstore_q:
    vmovsd  %xmm0, (%r8)              /* q[i] = dot */

    /* advance row pointer by one row (8*m bytes), r and q by one double */
    lea     (%rdx,%rdi,8), %rdx
    add     $8, %r10
    add     $8, %r8
    dec     %rsi
    jmp     .Lrows

.Ldone:
    vzeroupper
    ret
    .size   bicg, .-bicg
