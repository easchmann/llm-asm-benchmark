/* void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * Computes:
 *   s[j] = 0                      for j = 0..m-1
 *   q[i] = sum_j A[i][j] * p[j]   for i = 0..n-1
 *   s[j] += r[i] * A[i][j]        for i = 0..n-1, j = 0..m-1
 *
 * GNU assembler, AT&T syntax, System V AMD64.
 * Uses AVX/AVX2 (no AVX-512), no function calls.
 */

    .text
    .globl  bicg
    .type   bicg,@function
bicg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Register assignment:
     *   rbx = m
     *   rbp = pointer to r[i] (advanced by 8 each row)
     *   r12 = pointer to current row of A (advanced by 8*m each row)
     *   r13 = base pointer of s
     *   r14 = pointer to q (advanced by 8 each row)
     *   r15 = base pointer of p
     *   rax = element counter, rdx = row cursor, rcx = s cursor,
     *   r9  = p cursor, rsi = outer row countdown
     */
    mov     %rdi, %rbx              /* m */
    mov     %rdx, %r12              /* A base = row 0 */
    mov     %rcx, %r13              /* s base */
    mov     %r8,  %r14              /* q */
    mov     %r9,  %r15              /* p base */
    mov     56(%rsp), %rbp          /* 7th argument: r (ret addr + 6 pushes) */
                                    /* rsi = n, used as row countdown */

    /* ---- zero s[0..m-1] ---- */
    vpxor   %ymm0, %ymm0, %ymm0
    mov     %rbx, %rax
    mov     %r13, %rcx
.Lzero_vec:
    cmp     $4, %rax
    jl      .Lzero_tail
    vmovupd %ymm0, (%rcx)
    add     $32, %rcx
    sub     $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    test    %rax, %rax
    je      .Lzeroed
.Lzero_t:
    vmovsd  %xmm0, (%rcx)
    add     $8, %rcx
    dec     %rax
    jne     .Lzero_t
.Lzeroed:

    /* ---- outer loop over rows i = 0..n-1 ---- */
.Lrow:
    mov     %r12, %rdx              /* rdx -> A[i][0] */
    mov     %r13, %rcx              /* rcx -> s[0] */
    mov     %r15, %r9               /* r9  -> p[0] */

    /* ---- q[i] = sum_j A[i][j] * p[j] (vectorized dot product) ---- */
    vpxor   %ymm2, %ymm2, %ymm2     /* accumulator, 4 partial sums */
    mov     %rbx, %rax
.Ldot_vec:
    cmp     $4, %rax
    jl      .Ldot_tail
    vmovupd (%rdx), %ymm0
    vmovupd (%r9), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    add     $32, %rdx
    add     $32, %r9
    sub     $4, %rax
    jmp     .Ldot_vec
.Ldot_tail:
    test    %rax, %rax
    je      .Ldot_done
.Ldot_t:
    vmovsd  (%rdx), %xmm0
    vmulsd  (%r9), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    add     $8, %rdx
    add     $8, %r9
    dec     %rax
    jne     .Ldot_t
.Ldot_done:
    /* horizontal sum of the 4 lanes */
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14)
    add     $8, %r14

    /* ---- s[j] += r[i] * A[i][j] for all j ---- */
    mov     %rbx, %rax
    shl     $3, %rax                /* 8*m */
    sub     %rax, %rdx              /* reset rdx to A[i][0] */
    sub     %rax, %r9               /* reset r9 to p[0] */
    mov     %r13, %rcx              /* rcx -> s[0] */
    vbroadcastsd (%rbp), %ymm3      /* ymm3 = r[i] in all lanes */

.Ls_vec:
    cmp     $4, %rax
    jl      .Ls_tail
    vmovupd (%rdx), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  (%rcx), %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    add     $32, %rdx
    add     $32, %rcx
    sub     $4, %rax
    jmp     .Ls_vec
.Ls_tail:
    test    %rax, %rax
    je      .Lrow_end
.Ls_t:
    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vaddsd  (%rcx), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    add     $8, %rdx
    add     $8, %rcx
    dec     %rax
    jne     .Ls_t
.Lrow_end:
    mov     %rbx, %rax
    shl     $3, %rax
    add     %rax, %r12              /* next row of A */
    add     $8, %rbp                /* next element of r */
    dec     %rsi
    jne     .Lrow

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   bicg, .-bicg
