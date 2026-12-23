/* void bicg(long m, long n, const double *A, double *s, double *q,
             const double *p, const double *r)
 *
 * q = A p, s = A^T r, with A an n x m row-major matrix.
 * AVX (no FMA3, no AVX-512). Vectorizes over j in chunks of 4 doubles
 * plus a scalar tail for the last m % 4 elements of each row.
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

    /* r was the 7th argument: at 8(%rsp) on entry, 56(%rsp) after 6 pushes */
    mov     56(%rsp), %r14

    /* r12 = A */
    mov     %rdx, %r12

    /* rbx = m * 8              (row byte count) */
    mov     %rdi, %rbx
    shl     $3, %rbx
    /* r15 = (m & ~3) * 8       (vector-part byte count) */
    mov     %rdi, %r13
    and     $-4, %r13
    shl     $3, %r13
    mov     %r13, %r15

    /* -------- pass 0: zero s (output-only, initial contents undefined).
       Stores are done as pairs of unaligned 128-bit stores. */
    vxorpd  %ymm2, %ymm2, %ymm2      /* ymm2 = 0 */
    vextractf128 $1, %ymm2, %xmm1    /* xmm1 = 0 too (extract once) */
    xor     %eax, %eax               /* rax = byte offset into s */
1:  cmp     %r15, %rax
    jae     2f
    vmovupd %xmm2, (%rcx,%rax)
    vmovupd %xmm1, 16(%rcx,%rax)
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
    test    %rbp, %rbp
    jz      9f

    .p2align 4
10: /* ---- row i: r12 = A + i*m*8, r14 -> r[i], r8 -> q[i] ---- */
    /* broadcast r[i] into all four lanes of ymm3 using only basic ops */
    vmovsd      (%r14), %xmm3         /* xmm3 = {r[i], ?} */
    vpermilpd   $0, %xmm3, %xmm3      /* xmm3 = {r[i], r[i]} */
    vinsertf128 $1, %xmm3, %ymm3, %ymm3 /* ymm3 = {r, r, r, r} */

    vxorpd  %ymm2, %ymm2, %ymm2      /* vector q accumulator */
    xor     %eax, %eax               /* rax = byte offset into row */

11: /* vector part: j = 0 .. (m&~3)-1, 4 doubles at a time. */
    cmp     %r15, %rax
    jae     13f
    vmovupd (%r12,%rax), %ymm0       /* A chunk */
    vmovupd (%r9,%rax), %ymm1        /* p chunk */
    vmulpd  %ymm1, %ymm0, %ymm1      /* ymm1 = A*p */
    vaddpd  %ymm1, %ymm2, %ymm2      /* qacc += A*p */
    vmulpd  %ymm3, %ymm0, %ymm0      /* ymm0 = A*r[i] */
    vmovupd (%rcx,%rax), %ymm4       /* ymm4 = s[j..j+3] */
    vaddpd  %ymm0, %ymm4, %ymm4      /* ymm4 += A*r[i] */
    vmovupd %xmm4, (%rcx,%rax)       /* store low half of s chunk */
    vextractf128 $1, %ymm4, %xmm5
    vmovupd %xmm5, 16(%rcx,%rax)     /* store high half of s chunk */
    add     $32, %rax
    jmp     11b

13: /* scalar tail: j = (m&~3) .. m-1.  The scalar q accumulator is zeroed
       here, at the loop head, ONCE per row -- NOT inside the loop body:
       the backedge below jumps to label 14, skipping this zeroing, so the
       accumulator survives across tail iterations.  Zeroing here covers
       both entry paths (fallthrough from the vector loop and direct entry
       when m < 4), and leaves xmm4 = 0 when the tail is empty because the
       zeroing happens before the empty-tail check falls through to 15. */
    vxorpd  %xmm4, %xmm4, %xmm4      /* scalar q accumulator (tail) */
    cmp     %rbx, %rax
    jae     15f
14: vmovsd  (%r12,%rax), %xmm5       /* a = A[i][j] */
    vmulsd  (%r9,%rax), %xmm5, %xmm6 /* a * p[j] */
    vaddsd  %xmm6, %xmm4, %xmm4      /* accumulate into tail q sum */
    vmulsd  (%r14), %xmm5, %xmm5     /* a * r[i] */
    vaddsd  (%rcx,%rax), %xmm5, %xmm5 /* + s[j] */
    vmovsd  %xmm5, (%rcx,%rax)       /* s[j] = result */
    add     $8, %rax
    cmp     %rbx, %rax
    jb      14b

15: /* horizontal reduction of ymm2 -> scalar */
    vextractf128 $1, %ymm2, %xmm1    /* high two lanes */
    vaddpd  %xmm1, %xmm2, %xmm0      /* lane0 = a0+a2, lane1 = a1+a3 */
    vpermilpd $1, %xmm0, %xmm1       /* swap lanes */
    vaddsd  %xmm1, %xmm0, %xmm0      /* full vector-part sum */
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
