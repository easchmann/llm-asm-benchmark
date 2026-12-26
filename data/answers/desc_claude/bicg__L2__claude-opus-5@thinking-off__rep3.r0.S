    .text
    .globl bicg
    .type bicg, @function

/*
   void bicg(long m, long n, const double *A, double *s, double *q,
             const double *p, const double *r)

   rdi = m          columns of A; length of s and p
   rsi = n          rows of A;    length of q and r
   rdx = A          n x m, row-major: A[i*m + j]
   rcx = s          out, m elements
   r8  = q          out, n elements
   r9  = p          m elements
   16(%rbp) = r     n elements

   Computes  s = A^T * r   and   q = A * p.

   Strategy: zero s, then make a single pass over A by rows.  For row i
   we simultaneously accumulate the dot product A[i][:] . p (giving q[i])
   and add r[i] * A[i][:] into s[:].  Each element of A is loaded once.
   Only SSE2 / AVX / AVX2 instructions are used (no FMA, no AVX-512).
*/

bicg:
    push    %rbp
    mov     %rsp, %rbp
    push    %r12
    push    %r13
    push    %r14

    mov     16(%rbp), %r14              /* r: 7th argument, on the stack */

    mov     %rdi, %r10
    and     $-4, %r10                   /* m4 = m & ~3 : vectorizable span */

    /* ---------------- s[0..m-1] = 0 ---------------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rax, %rax
    test    %r10, %r10
    je      .Lzs_tail
.Lzs_loop:
    vmovupd %ymm0, (%rcx,%rax,8)
    add     $4, %rax
    cmp     %r10, %rax
    jb      .Lzs_loop
.Lzs_tail:
    cmp     %rdi, %rax
    jae     .Lzs_done
.Lzs_one:
    vmovsd  %xmm0, (%rcx,%rax,8)
    add     $1, %rax
    cmp     %rdi, %rax
    jb      .Lzs_one
.Lzs_done:

    /* ---------------- row loop ---------------- */
    mov     %rdi, %r13
    shl     $3, %r13                    /* row stride in bytes = 8*m */
    mov     %rdx, %r12                  /* current row of A */
    xor     %r11, %r11                  /* i = 0 */

.Lrow_loop:
    vbroadcastsd (%r14,%r11,8), %ymm3   /* r[i] in all lanes */
    vxorpd  %ymm1, %ymm1, %ymm1         /* q[i] accumulator */
    xor     %rax, %rax                  /* j = 0 */

    test    %r10, %r10
    je      .Lcol_tail

.Lcol_loop:
    vmovupd (%r12,%rax,8), %ymm4        /* a  = A[i][j..j+3] */
    vmovupd (%r9,%rax,8),  %ymm5        /* pv = p[j..j+3]    */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1         /* qacc += a * pv */
    vmulpd  %ymm4, %ymm3, %ymm6         /* a * r[i] */
    vmovupd (%rcx,%rax,8), %ymm7        /* s[j..j+3] */
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rcx,%rax,8)
    add     $4, %rax
    cmp     %r10, %rax
    jb      .Lcol_loop

.Lcol_tail:
    /* horizontal sum of ymm1 -> xmm1 (low lane) */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    cmp     %rdi, %rax
    jae     .Lrow_store
.Lcol_one:
    vmovsd  (%r12,%rax,8), %xmm4        /* A[i][j] */
    vmovsd  (%r9,%rax,8),  %xmm5        /* p[j]    */
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm4, %xmm3, %xmm6         /* r[i] * A[i][j] */
    vmovsd  (%rcx,%rax,8), %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%rcx,%rax,8)
    add     $1, %rax
    cmp     %rdi, %rax
    jb      .Lcol_one

.Lrow_store:
    vmovsd  %xmm1, (%r8,%r11,8)         /* q[i] */

    add     %r13, %r12                  /* advance to next row */
    add     $1, %r11
    cmp     %rsi, %r11
    jb      .Lrow_loop

    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
