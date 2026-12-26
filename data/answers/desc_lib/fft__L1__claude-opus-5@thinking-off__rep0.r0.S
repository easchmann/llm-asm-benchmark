/* call-id: 582285 */
/* void fft(long n, const double *tw, const double *x, double *y)
 *   rdi = n, rsi = tw, rdx = x, rcx = y
 *
 * y[k] = sum_j x[j] * w(j*k mod n),  w(m) = tw[m] for m < n/2,
 *                                    w(m) = -tw[m-n/2] for m >= n/2.
 *
 * Algorithm: copy x -> y, then perform in-place decimation-in-frequency
 * (Gentleman-Sande) radix-2 butterflies.  Each stage of length len uses
 * only twiddles tw[j*(n/len)] with j < len/2, i.e. indices < n/2, so the
 * supplied half-table is sufficient and no sign flipping is needed.
 * DIF leaves the spectrum in bit-reversed order, so a final bit-reversal
 * permutation of the n complex elements produces y in natural order.
 */

    .text
    .globl  fft
    .type   fft, @function
    .p2align 5
fft:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

/* ---------------- 1. copy 2*n doubles from x to y ---------------- */
    leaq    (%rdi,%rdi), %rax           /* 2n doubles to copy */
    xorq    %r8, %r8
    movq    %rax, %r9
    andq    $-4, %r9                    /* largest multiple of 4 */
.Lcopy4:
    cmpq    %r9, %r8
    jge     .Lcopy_tail
    vmovupd (%rdx,%r8,8), %ymm0
    vmovupd %ymm0, (%rcx,%r8,8)
    addq    $4, %r8
    jmp     .Lcopy4
.Lcopy_tail:
    cmpq    %rax, %r8
    jge     .Lcopy_done
    vmovsd  (%rdx,%r8,8), %xmm0
    vmovsd  %xmm0, (%rcx,%r8,8)
    incq    %r8
    jmp     .Lcopy_tail
.Lcopy_done:

    cmpq    $1, %rdi                    /* n == 1: y = x, w(0) = 1 */
    je      .Ldone

/* ---------------- 2. DIF butterfly stages ----------------
 * r12 = len, r13 = step = n/len, rbx = half = len/2,
 * rbp = block start s, r11 = j, r10 = &tw[j*step],
 * r14 = &y[2*(s+j)], r15 = &y[2*(s+j+half)]
 */
    movq    %rdi, %r12                  /* len  = n */
    movq    $1, %r13                    /* step = 1 */

.Lstage:
    movq    %r12, %rbx
    shrq    $1, %rbx                    /* half = len/2 */
    xorq    %rbp, %rbp                  /* s = 0 */

.Lblock:
    cmpq    %rdi, %rbp
    jge     .Lstage_next

    leaq    (%rcx,%rbp,8), %r14
    leaq    (%r14,%rbp,8), %r14         /* &y[2*s] */
    leaq    (%r14,%rbx,8), %r15
    leaq    (%r15,%rbx,8), %r15         /* &y[2*(s+half)] */

    movq    %rsi, %r10                  /* tw */
    xorq    %r11, %r11                  /* j = 0 */

    /* --- j = 0: twiddle factor is 1, skip the multiply --- */
    vmovupd (%r14), %xmm0
    vmovupd (%r15), %xmm1
    vaddpd  %xmm1, %xmm0, %xmm2
    vsubpd  %xmm1, %xmm0, %xmm3
    vmovupd %xmm2, (%r14)
    vmovupd %xmm3, (%r15)
    incq    %r11
    addq    $16, %r14
    addq    $16, %r15
    leaq    (%r10,%r13,8), %r10
    leaq    (%r10,%r13,8), %r10         /* tw += step complex */

    /* --- 2-complex-wide AVX path; needs contiguous twiddles --- */
    cmpq    $1, %r13
    jne     .Lj_scalar
    movq    %rbx, %rax
    subq    %r11, %rax
    cmpq    $2, %rax
    jl      .Lj_scalar

    .p2align 4
.Lj_vec:
    vmovupd (%r14), %ymm0               /* a: ar0 ai0 ar1 ai1 */
    vmovupd (%r15), %ymm1               /* b                  */
    vmovupd (%r10), %ymm4               /* w: wr0 wi0 wr1 wi1 */
    vaddpd  %ymm1, %ymm0, %ymm2         /* a+b */
    vsubpd  %ymm1, %ymm0, %ymm3         /* d: dr0 di0 dr1 di1 */
    vmovupd %ymm2, (%r14)
    vmovddup  %ymm4, %ymm5              /* wr0 wr0 wr1 wr1 */
    vunpckhpd %ymm4, %ymm4, %ymm6       /* wi0 wi0 wi1 wi1 */
    vshufpd   $0x5, %ymm3, %ymm3, %ymm7 /* di0 dr0 di1 dr1 */
    vmulpd    %ymm5, %ymm3, %ymm8       /* dr*wr , di*wr */
    vmulpd    %ymm6, %ymm7, %ymm9       /* di*wi , dr*wi */
    vaddsubpd %ymm9, %ymm8, %ymm10      /* dr*wr-di*wi , di*wr+dr*wi */
    vmovupd %ymm10, (%r15)
    addq    $2, %r11
    addq    $32, %r14
    addq    $32, %r15
    addq    $32, %r10
    movq    %rbx, %rax
    subq    %r11, %rax
    cmpq    $2, %rax
    jge     .Lj_vec

    .p2align 4
.Lj_scalar:
    cmpq    %rbx, %r11
    jge     .Lblock_next
    vmovupd (%r14), %xmm0               /* a = (ar, ai) */
    vmovupd (%r15), %xmm1               /* b = (br, bi) */
    vmovupd (%r10), %xmm4               /* w = (wr, wi) */
    vaddpd  %xmm1, %xmm0, %xmm2
    vsubpd  %xmm1, %xmm0, %xmm3         /* d = (dr, di) */
    vmovupd %xmm2, (%r14)
    vmovddup  %xmm4, %xmm5              /* wr wr */
    vunpckhpd %xmm4, %xmm4, %xmm6       /* wi wi */
    vshufpd   $0x1, %xmm3, %xmm3, %xmm7 /* di dr */
    vmulpd    %xmm5, %xmm3, %xmm8
    vmulpd    %xmm6, %xmm7, %xmm9
    vaddsubpd %xmm9, %xmm8, %xmm10
    vmovupd %xmm10, (%r15)
    incq    %r11
    addq    $16, %r14
    addq    $16, %r15
    leaq    (%r10,%r13,8), %r10
    leaq    (%r10,%r13,8), %r10
    jmp     .Lj_scalar

.Lblock_next:
    addq    %r12, %rbp                  /* s += len */
    jmp     .Lblock

.Lstage_next:
    shrq    $1, %r12                    /* len  /= 2 */
    shlq    $1, %r13                    /* step *= 2 */
    cmpq    $2, %r12
    jge     .Lstage

/* ---------------- 3. bit-reversal permutation ---------------- */
    xorq    %rbx, %rbx                  /* i = 0      */
    xorq    %rbp, %rbp                  /* j = rev(i) */

.Lbitrev:
    cmpq    %rbp, %rbx
    jge     .Lbitrev_adv                /* swap only when i < j */
    leaq    (%rcx,%rbx,8), %r14
    leaq    (%r14,%rbx,8), %r14
    leaq    (%rcx,%rbp,8), %r15
    leaq    (%r15,%rbp,8), %r15
    vmovupd (%r14), %xmm0
    vmovupd (%r15), %xmm1
    vmovupd %xmm1, (%r14)
    vmovupd %xmm0, (%r15)

.Lbitrev_adv:
    movq    %rdi, %rax
    shrq    $1, %rax                    /* m = n/2 */
.Lrev_loop:
    testq   %rax, %rax
    je      .Lrev_set
    movq    %rax, %r8
    andq    %rbp, %r8
    je      .Lrev_set
    xorq    %rax, %rbp                  /* j ^= m  */
    shrq    $1, %rax                    /* m >>= 1 */
    jmp     .Lrev_loop
.Lrev_set:
    orq     %rax, %rbp                  /* j |= m  */
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lbitrev

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   fft, .-fft
    .section .note.GNU-stack,"",@progbits
