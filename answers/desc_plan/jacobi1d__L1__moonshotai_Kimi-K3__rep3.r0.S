/* jacobi1d.S
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A (in/out), rcx = B (in/out)
 *
 * One time step is exactly two stencil sweeps:
 *     B[i] = (A[i-1] + A[i] + A[i+1]) / 3,  i = 1 .. n-2
 *     A[i] = (B[i-1] + B[i] + B[i+1]) / 3,  i = 1 .. n-2
 * Each sweep only reads src and only writes dst, and A/B do not overlap,
 * so a sweep is trivially vectorizable.  We run one generic sweep
 * 2*tsteps times, exchanging the src/dst pointer roles after every sweep;
 * the total number of sweeps is even, so all results end up in the caller's
 * A and B with no copy-back.  Elements 0 and n-1 of both arrays are never
 * stored, so they keep their boundary values while still being read as
 * stencil inputs.
 *
 * Register use:
 *   rdx  current src pointer          rcx  current dst pointer
 *   r8   sweeps remaining (= 2*tsteps)
 *   r9   vector loop end byte offset = 8*(1 + 4*((n-2)/4))
 *   r10  scalar loop end byte offset = 8*(n-1)
 *   rax  byte offset of current element group (= 8*i, starts at 8)
 *   ymm4 [3.0, 3.0, 3.0, 3.0] (xmm4 serves the scalar tail)
 * Only caller-saved registers are used; no stack frame, no calls.
 */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    test    %rdi, %rdi
    jle     .Learly_ret                 /* tsteps <= 0: nothing to do (not
                                           required, costs almost nothing) */

    /* --- one-time setup --- */
    lea     -2(%rsi), %r10              /* m = n - 2 (interior count, >= 1) */
    mov     %r10, %rax
    shr     $2, %rax                    /* k = m / 4 (vector groups) */
    shl     $5, %rax                    /* 32*k */
    lea     8(%rax), %r9                /* r9 = 8*(1 + 4k): vector end offset */
    lea     8(,%r10,8), %r10            /* r10 = 8*(m+1) = 8*(n-1): scalar end */
    lea     (%rdi,%rdi), %r8            /* r8 = 2*tsteps: sweep counter */
    vbroadcastsd .LC3(%rip), %ymm4      /* ymm4 = 3.0 in all lanes */

    /* ---------------- one sweep: dst[i] = (src[i-1]+src[i]+src[i+1])/3 --- */
.Lsweep:
    mov     $8, %eax                    /* rax = 8*i, start at i = 1 */

    /* vector body: 4 doubles per iteration, unaligned overlapping loads */
.Lvec:
    cmp     %r9, %rax
    jae     .Ltail
    vmovupd -8(%rdx,%rax), %ymm0        /* src[i-1 .. i+2] */
    vmovupd (%rdx,%rax), %ymm1          /* src[i   .. i+3] */
    vmovupd 8(%rdx,%rax), %ymm2         /* src[i+1 .. i+4] (top read <= n-1) */
    vaddpd  %ymm1, %ymm0, %ymm3         /* (src[i-1] + src[i]) */
    vaddpd  %ymm2, %ymm3, %ymm3         /*   + src[i+1], C evaluation order */
    vdivpd  %ymm4, %ymm3, %ymm3         /*   / 3.0, correctly rounded */
    vmovupd %ymm3, (%rcx,%rax)          /* dst[i .. i+3], max i = 4k <= n-2 */
    add     $32, %rax
    jmp     .Lvec

    /* scalar tail: 0..3 remaining interior elements (m mod 4) */
.Ltail:
    cmp     %r10, %rax
    jae     .Lsweep_end
    vmovsd  -8(%rdx,%rax), %xmm0        /* src[i-1] */
    vaddsd  (%rdx,%rax), %xmm0, %xmm0   /* + src[i]   */
    vaddsd  8(%rdx,%rax), %xmm0, %xmm0  /* + src[i+1] */
    vdivsd  %xmm4, %xmm0, %xmm0         /* / 3.0 */
    vmovsd  %xmm0, (%rcx,%rax)          /* dst[i] */
    add     $8, %rax
    jmp     .Ltail

.Lsweep_end:
    xchg    %rdx, %rcx                  /* old dst becomes the new src */
    dec     %r8
    jnz     .Lsweep

    vzeroupper                          /* clean upper YMM state for caller */
    ret

.Learly_ret:                            /* no AVX used on this path */
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC3:
    .double 3.0
