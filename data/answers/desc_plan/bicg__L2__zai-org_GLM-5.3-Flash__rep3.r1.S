/* void bicg(long m, long n, const double *A, double *s, double *q,
             const double *p, const double *r)
 *
 * Computes s = A^T r and q = A p, with A an n x m row-major matrix.
 * Uses AVX (256-bit, 4 doubles per vector), no FMA3, no AVX-512.
 *
 * SysV entry: rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
 *             8(%rsp) = r
 */
    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* fetch stack argument r (was at 8(%rsp) on entry, now at 56(%rsp)) */
    mov     56(%rsp), %r14

    /* r12 = A */
    mov     %rdx, %r12

    /* rbx = m * 8                       (total row byte count) */
    mov     %rdi, %rbx
    shl     $3, %rbx
    /* r15 = (m & ~3) * 8                (vector-part byte count) */
    mov     %rdi, %r13
    and     $-4, %r13
    shl     $3, %r13
    mov     %r13, %r15

    /* -------- pass 0: zero s (output-only, initial contents undefined) */
    vxorpd  %ymm2, %ymm2, %ymm2      /* %xmm2 low lane is 0.0 as well */
    xor     %eax, %eax               /* rax = byte offset into s */
1:  cmp     %r15, %rax
    jae     2f
    vmovupd %ymm2, (%rcx,%rax)
    add     $32, %rax
    jmp     1b
2:  cmp     %rbx, %rax
    jae     3f
    vmovsd  %xmm2, (%rcx,%rax)
    add     $8, %rax
    jmp     2b
3:
    /* -------- main loop over rows i = 0 .. n-1 */
    mov     %rsi, %rbp               /* row counter */
    /* r12 = A, r8 = q, r9 = p, r14 = r, rcx = s */
    test    %rbp, %rbp
    jz      9f

    .p2align 4
10: /* ---- row i: r12 = A + i*m*8 ---- */
    vmovddup (%r14), %ymm3           /* broadcast r[i] into all lanes */
    vxorpd  %ymm2, %ymm2, %ymm2      /* vector q accumulator */
    vxorpd  %xmm4, %xmm4, %xmm4      /* scalar q accumulator (tail) */
    xor     %eax, %eax               /* rax = byte offset into row */

11: /* vector part: j = 0 .. (m&~3)-1, 4 doubles at a time */
    cmp     %r15, %rax
    jae     13f
    vmovupd (%r12,%rax), %ymm0       /* A chunk */
    vmovupd (%r9,%rax), %ymm1        /* p chunk */
    vmulpd  %ymm1, %ymm0, %ymm1      /* A*p */
    vaddpd  %ymm1, %ymm2, %ymm2      /* qacc += A*p */
    vmulpd  %ymm3, %ymm0, %ymm0      /* A*r[i] */
    vaddpd  (%rcx,%rax), %ymm0, %ymm0 /* += s[j] */
    vmovupd %ymm0, (%rcx,%rax)       /* s[j] = result */
    add     $32, %rax
    jmp     11b

13: /* scalar tail: j = (m&~3) .. m-1 */
    cmp     %rbx, %rax
    jae     15f
    vmovsd  (%r12,%rax), %xmm5       /* a = A[i][j] */
    vmulsd  (%r9,%rax), %xmm5, %xmm6 /* a * p[j] */
    vaddsd  %xmm6, %xmm4, %xmm4      /* accumulate into tail q sum */
    vmulsd  (%r14), %xmm5, %xmm5     /* a * r[i] */
    vaddsd  (%rcx,%rax), %xmm5, %xmm5 /* + s[j] */
    vmovsd  %xmm5, (%rcx,%rax)       /* s[j] = result */
    add     $8, %rax
    jmp     13b

15: /* horizontal reduction of ymm2 into a scalar */
    vextractf128 $1, %ymm2, %xmm1    /* high two lanes */
    vaddpd  %xmm1, %xmm2, %xmm0      /* pairwise add -> 2 partial sums */
    vpermilpd $1, %xmm0, %xmm1       /* swap low/high within xmm0 */
    vaddsd  %xmm1, %xmm0, %xmm0      /* full vector-part sum for q[i] */
    vaddsd  %xmm4, %xmm0, %xmm0      /* add the tail sum */
    vmovsd  %xmm0, (%r8)             /* q[i] = result */

    /* advance one row */
    add     %rbx, %r12
    add     $8, %r8
    add     $8, %r14
    dec     %rbp
    jnz     10b

9:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   bicg, .-bicg
