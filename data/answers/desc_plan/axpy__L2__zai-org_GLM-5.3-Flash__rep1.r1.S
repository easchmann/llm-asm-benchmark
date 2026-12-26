/* axpy: y = a*x + y, y[i] += a * x[i], i = 0..n-1
 *
 * System V AMD64: n in %rdi (long), a in %xmm0 (double), x in %rsi, y in %rdx.
 * Uses AVX (256-bit) when available, otherwise SSE2 (128-bit). No AVX-512.
 */

    .text
    .globl  axpy
    .type   axpy, @function
    .p2align 4
axpy:
    /* Incoming: n=%rdi, a=%xmm0, x=%rsi, y=%rdx.
     * CPUID / XGETBV clobber rax, rcx, rdx (and rbx), so save y in %r8 first.
     * %xmm0, %rsi, %rdi are preserved by CPUID. rbx is callee-saved and gets
     * clobbered by CPUID, so it is saved/restored around the cpuid below.
     */
    movq    %rdx, %r8

    /* Feature check: CPUID leaf 1, ECX bit 28 (AVX) and bit 27 (OSXSAVE). */
    pushq   %rbx                    /* CPUID destroys ebx (callee-saved) */
    movl    $1, %eax
    cpuid
    movl    %ecx, %r9d
    popq    %rbx
    andl    $((1<<28)|(1<<27)), %r9d
    cmpl    $((1<<28)|(1<<27)), %r9d
    jne     .Lsse2

    /* OSXSAVE + AVX present: XGETBV(0) must show XMM (bit 1) and
     * YMM (bit 2) state enabled. XGETBV clobbers edx:eax and ecx only;
     * rdx is restored from r8 below, and ecx is dead afterwards. */
    xorl    %ecx, %ecx
    xgetbv
    andl    $0x6, %eax
    cmpl    $0x6, %eax
    jne     .Lsse2

/* ---------------- AVX path: process 4 doubles per vector iteration -------- */
    movq    %r8, %rdx              /* restore y pointer (rdx was clobbered) */

    /* Broadcast a into all four lanes of ymm0.
     * VEX-encoded xmm writes zero the upper 128 bits, so after the
     * unpck the ymm0 upper half is defined (= 0); vinsertf128 then
     * replaces the high lane with xmm0 = {a,a}, giving {a,a,a,a}.
     * Only AVX1 instructions are used here (no AVX2 needed). */
    vunpcklpd %xmm0, %xmm0, %xmm0        /* xmm0 = {a, a} */
    vinsertf128 $1, %xmm0, %ymm0, %ymm0  /* ymm0 = {a, a, a, a} */

    /* Scalar prologue: handle rem = n & 3 leftover elements first, so the
     * main loop sees an exact multiple of 4. Zero iterations skip cleanly. */
    movq    %rdi, %r9
    andq    $3, %r9
    testq   %r9, %r9
    je      .Lavxset
.Lavxscalar:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1          /* a * x[i] */
    vaddsd  (%rdx), %xmm1, %xmm1         /* + y[i] */
    vmovsd  %xmm1, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r9
    jne     .Lavxscalar

    /* Main vector loop: n >> 2 iterations of 4 doubles (32 bytes). */
.Lavxset:
    movq    %rdi, %r10
    shrq    $2, %r10
    testq   %r10, %r10
    je      .Lavxdone
.Lavxvec:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1          /* ymm1 = a * x[4] */
    vaddpd  (%rdx), %ymm1, %ymm1         /* ymm1 = a*x + y[4] */
    vmovupd %ymm1, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %r10
    jne     .Lavxvec
.Lavxdone:
    vzeroupper
    ret

/* ---------------- SSE2 fallback path: 2 doubles per vector iteration ------ */
.Lsse2:
    movq    %r8, %rdx              /* restore y pointer */

    /* Broadcast a to both 64-bit lanes of xmm0 (mulpd/addpd use both). */
    unpcklpd %xmm0, %xmm0

    /* Scalar prologue: n & 1 leftover element (0 or 1). */
    testq   $1, %rdi
    je      .Lsse2set
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdx), %xmm1
    movsd   %xmm1, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx

    /* Main vector loop: n >> 1 iterations of 2 doubles (16 bytes). */
.Lsse2set:
    movq    %rdi, %r10
    shrq    $1, %r10
    testq   %r10, %r10
    je      .Ldone
.Lsse2vec:
    movupd  (%rsi), %xmm1
    mulpd   %xmm0, %xmm1
    addpd   (%rdx), %xmm1
    movupd  %xmm1, (%rdx)
    addq    $16, %rsi
    addq    $16, %rdx
    decq    %r10
    jne     .Lsse2vec
.Ldone:
    ret

    .size   axpy, .-axpy
