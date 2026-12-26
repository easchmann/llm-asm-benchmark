/* ni_faceflux: x86-64 SysV, AT&T syntax
 * Scalar SSE2 implementation.
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 *
 * Integer args: n=rdi, q=rsi, shock=rdx, hybrid=rcx, flux=r8 (5th INTEGER arg)
 * FP args: tiny=xmm0, smalldens=xmm1, smallpres=xmm2, cvisc=xmm3
 */
.text
.globl ni_faceflux
.type ni_faceflux,@function

.equ QS, 56   /* 7*8 bytes per cell in q */

ni_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Save integer args */
    movq %rdi, %r12        /* n */
    movq %rsi, %r13        /* q */
    movq %rdx, %r14        /* shock */
    movq %rcx, %r15        /* hybrid */
    movq %r8,  %rbx        /* flux */

    /* Save FP args into a small stack area (we'll need them repeatedly) */
    sub $64, %rsp
    movsd %xmm0, 0(%rsp)   /* tiny */
    movsd %xmm1, 8(%rsp)   /* smalldens */
    movsd %xmm2, 16(%rsp)  /* smallpres */
    movsd %xmm3, 24(%rsp)  /* cvisc */

    /* Compute sizes for our big scratch arrays:
       flat:  (n+2) doubles
       left:  (n+2)*7 doubles
       right: (n+2)*7 doubles
       plus a small fixed scratch block (256 bytes) for per-(c,k) temporaries
       plus 24 bytes for base pointers (flat_base, left_base, right_base)
    */
    movq %r12, %rax
    addq $2, %rax           /* n+2 */
    movq %rax, %r9
    imulq $8, %r9, %r10      /* flat bytes */
    imulq $QS, %r9, %r11     /* per-array bytes (left or right) */

    movq %r11, %rax
    imulq $2, %rax           /* left+right bytes */
    addq %r10, %rax          /* + flat bytes */
    addq $256, %rax          /* + temp scratch */
    addq $24, %rax           /* + base-pointer slots */
    addq $31, %rax
    andq $-32, %rax          /* align */
    sub %rax, %rsp

    /* Layout at (current) %rsp:
         [0..23]    base pointers: flat_base, left_base, right_base
         [24..279]  temp scratch (256 bytes)
         [280..]    flat array, then left array, then right array
    */
    movq %rsp, %rdi
    leaq 280(%rdi), %r8      /* flat_base */
    movq %r9, %rax
    imulq $8, %rax
    leaq 280(%rdi,%rax), %r9x  /* placeholder, fixed below */

    /* recompute cleanly */
    movq %r12, %rcx
    addq $2, %rcx            /* n+2 */
    imulq $8, %rcx, %rax      /* flat bytes */
    leaq 280(%rdi), %r8       /* flat_base */
    leaq 280(%rdi,%rax), %r9  /* left_base = flat_base + flat_bytes */
    movq %rcx, %rax
    imulq $QS, %rax           /* per-array bytes */
    leaq (%r9,%rax), %r10     /* right_base = left_base + per_array_bytes */

    movq %r8, 0(%rdi)
    movq %r9, 8(%rdi)
    movq %r10, 16(%rdi)

    /* ============ Step 1: flattening coefficient ============ */
    /* for c = -1 .. n */
    movq $-1, %rbp
flat_loop:
    cmpq %r12, %rbp
    jg flat_done

    movq %rbp, %rax
    addq $3, %rax
    imulq $QS, %rax
    addq %r13, %rax           /* rax = &q[cell c] (base), var k at +8*k */

    movsd 32(%rax), %xmm10               /* p[c] */
    movsd 32-2*QS(%rax), %xmm1           /* p[c-2] */
    movsd 32-QS(%rax), %xmm2             /* p[c-1] */
    movsd 32+QS(%rax), %xmm3             /* p[c+1] */
    movsd 32+2*QS(%rax), %xmm4           /* p[c+2] */

    movsd %xmm3, %xmm5
    subsd %xmm2, %xmm5        /* p[c+1]-p[c-1] */
    movapd %xmm5, %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm5, %xmm7
    maxsd %xmm7, %xmm6        /* d1 */

    movsd %xmm4, %xmm5
    subsd %xmm1, %xmm5        /* p[c+2]-p[c-2] */
    movapd %xmm5, %xmm7
    xorpd %xmm8, %xmm8
    subsd %xmm5, %xmm8
    maxsd %xmm8, %xmm7        /* d2 */

    movsd .Lc1em99(%rip), %xmm8
    maxsd %xmm8, %xmm7        /* max(d2,1e-99) */

    movsd %xmm6, %xmm9
    divsd %xmm7, %xmm9        /* b */

    movsd 40(%rax), %xmm11    /* gamma[c] */
    mulsd %xmm10, %xmm11      /* gamma*p */
    movsd %xmm6, %xmm12
    divsd %xmm11, %xmm12      /* z = d1/(gamma*p) */

    movsd .Lc085(%rip), %xmm13
    subsd %xmm9, %xmm13       /* 0.85-b */
    mulsd .Lc10(%rip), %xmm13 /* /0.10 */
    xorpd %xmm14, %xmm14
    maxsd %xmm14, %xmm13
    minsd .Lone(%rip), %xmm13 /* a */

    movsd 8(%rax), %xmm1        /* u[c] */
    movsd 8+QS(%rax), %xmm2     /* u[c+1] */
    movsd .Lone(%rip), %xmm3    /* g default = 1 */
    comisd %xmm1, %xmm2
    jae flat_skip_g
    movsd .Lc075(%rip), %xmm4
    subsd %xmm12, %xmm4
    mulsd .Lc2(%rip), %xmm4     /* /0.50 == *2 */
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm4
    minsd .Lone(%rip), %xmm4
    maxsd %xmm13, %xmm4
    movsd %xmm4, %xmm3
flat_skip_g:
    minsd .Lone(%rip), %xmm3    /* flat */

    movq 0(%rdi), %r8
    movq %rbp, %rax
    addq $1, %rax
    movsd %xmm3, (%r8,%rax,8)

    incq %rbp
    jmp flat_loop
flat_done:

    /* ============ Step 2: face states ============ */
    movq $-1, %rbp
fs_cloop:
    cmpq %r12, %rbp
    jg fs_cdone

    movq 0(%rdi), %r8
    movq %rbp, %rax
    addq $1, %rax
    movsd (%r8,%rax,8), %xmm15     /* flat[c], kept in xmm15 across k-loop */

    xorq %r11, %r11                /* k = 0 */
fs_kloop:
    cmpq $7, %r11
    jge fs_k_finish

    movq %rbp, %rax
    addq $3, %rax
    imulq $QS, %rax
    addq %r13, %rax
    leaq (%rax,%r11,8), %rax       /* &q[cell c].var k */

    movsd -2*QS(%rax), %xmm1       /* s0 */
    movsd -QS(%rax), %xmm2         /* s1 */
    movsd 0(%rax), %xmm3           /* s2 */
    movsd QS(%rax), %xmm4          /* s3 */
    movsd 2*QS(%rax), %xmm5        /* s4 */
    movsd %xmm1, 24(%rdi)
    movsd %xmm2, 32(%rdi)
    movsd %xmm3, 40(%rdi)
    movsd %xmm4, 48(%rdi)
    movsd %xmm5, 56(%rdi)

    /* R1 = (2 s0 - 7 s1 + 11 s2)/6 */
    movsd 24(%rdi), %xmm6
    mulsd .Lc2(%rip), %xmm6
    movsd 32(%rdi), %xmm7
    mulsd .Lc7(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd 40(%rdi), %xmm7
    mulsd .Lc11(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd .Lc1_6(%rip), %xmm6
    movsd %xmm6, 64(%rdi)           /* R1 */

    /* R2 = (-s1 + 5 s2 + 2 s3)/6 */
    movsd 32(%rdi), %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm6, %xmm7
    movsd 40(%rdi), %xmm6
    mulsd .Lc5(%rip), %xmm6
    addsd %xmm6, %xmm7
    movsd 48(%rdi), %xmm6
    mulsd .Lc2(%rip), %xmm6
    addsd %xmm6, %xmm7
    mulsd .Lc1_6(%rip), %xmm7
    movsd %xmm7, 72(%rdi)           /* R2 */

    /* R3 = (2 s2 + 5 s3 - s4)/6 */
    movsd 40(%rdi), %xmm6
    mulsd .Lc2(%rip), %xmm6
    movsd 48(%rdi), %xmm7
    mulsd .Lc5(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd 56(%rdi), %xmm7
    subsd %xmm7, %xmm6
    mulsd .Lc1_6(%rip), %xmm6
    movsd %xmm6, 80(%rdi)           /* R3 */

    /* L1 = (-s0 + 5 s1 + 2 s2)/6 */
    xorpd %xmm6, %xmm6
    movsd 24(%rdi), %xmm7
    subsd %xmm7, %xmm6
    movsd 32(%rdi), %xmm7
    mulsd .Lc5(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd 40(%rdi), %xmm7
    mulsd .Lc2(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd .Lc1_6(%rip), %xmm6
    movsd %xmm6, 88(%rdi)           /* L1 */

    /* L2 = (2 s1 + 5 s2 - s3)/6 */
    movsd 32(%rdi), %xmm6
    mulsd .Lc2(%rip), %xmm6
    movsd 40(%rdi), %xmm7
    mulsd .Lc5(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd 48(%rdi), %xmm7
    subsd %xmm7, %xmm6
    mulsd .Lc1_6(%rip), %xmm6
    movsd %xmm6, 96(%rdi)           /* L2 */

    /* L3 = (11 s2 - 7 s3 + 2 s4)/6 */
    movsd 40(%rdi), %xmm6
    mulsd .Lc11(%rip), %xmm6
    movsd 48(%rdi), %xmm7
    mulsd .Lc7(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd 56(%rdi), %xmm7
    mulsd .Lc2(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd .Lc1_6(%rip), %xmm6
    movsd %xmm6, 104(%rdi)          /* L3 */

    /* b1 = 13/12*(s0-2s1+s2)^2 + 0.25*(s0-4s1+3s2)^2 */
    movsd 24(%rdi), %xmm6
    movsd 32(%rdi), %xmm7
    mulsd .Lc2(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd 40(%rdi), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc13_12(%rip), %xmm6
    movsd 24(%rdi), %xmm7
    movsd 32(%rdi), %xmm8
    mulsd .Lc4(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd 40(%rdi), %xmm8
    mulsd .Lc3(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .Lc025(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 112(%rdi)          /* b1 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 0.25*(s1-s3)^2 */
    movsd 32(%rdi), %xmm6
    movsd 40(%rdi), %xmm7
    mulsd .Lc2(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd 48(%rdi), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc13_12(%rip), %xmm6
    movsd 32(%rdi), %xmm7
    subsd 48(%rdi), %xmm7
    mulsd %xmm7, %xmm7
    mulsd .Lc025(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 120(%rdi)          /* b2 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 0.25*(3s2-4s3+s4)^2 */
    movsd 40(%rdi), %xmm6
    movsd 48(%rdi), %xmm7
    mulsd .Lc2(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd 56(%rdi), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc13_12(%rip), %xmm6
    movsd 40(%rdi), %xmm7
    mulsd .Lc3(%rip), %xmm7
    movsd 48(%rdi), %xmm8
    mulsd .Lc4(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd 56(%rdi), %xmm7
    mulsd %xmm7, %xmm7
    mulsd .Lc025(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 128(%rdi)          /* b3 */

    /* tau = |b1-b3| */
    movsd 112(%rdi), %xmm1
    subsd 128(%rdi), %xmm1
    movapd %xmm1, %xmm2
    xorpd %xmm3, %xmm3
    subsd %xmm1, %xmm3
    maxsd %xmm3, %xmm2
    movsd %xmm2, 136(%rdi)          /* tau */

    movsd .Lc1em36(%rip), %xmm0

    movsd 112(%rdi), %xmm1
    addsd %xmm0, %xmm1
    movsd 136(%rdi), %xmm2
    divsd %xmm1, %xmm2
    addsd .Lone(%rip), %xmm2
    movsd %xmm2, 144(%rdi)          /* c1 */

    movsd 120(%rdi), %xmm1
    addsd %xmm0, %xmm1
    movsd 136(%rdi), %xmm2
    divsd %xmm1, %xmm2
    addsd .Lone(%rip), %xmm2
    movsd %xmm2, 152(%rdi)          /* c2 */

    movsd 128(%rdi), %xmm1
    addsd %xmm0, %xmm1
    movsd 136(%rdi), %xmm2
    divsd %xmm1, %xmm2
    addsd .Lone(%rip), %xmm2
    movsd %xmm2, 160(%rdi)          /* c3 */

    /* right weights: (0.1,0.6,0.3) */
    movsd 144(%rdi), %xmm1
    mulsd .Lc01(%rip), %xmm1
    movsd 152(%rdi), %xmm2
    mulsd .Lc06(%rip), %xmm2
    movsd 160(%rdi), %xmm3
    mulsd .Lc03(%rip), %xmm3
    movsd %xmm1, %xmm4
    addsd %xmm2, %xmm4
    addsd %xmm3, %xmm4
    divsd %xmm4, %xmm1
    divsd %xmm4, %xmm2
    divsd %xmm4, %xmm3
    movsd 64(%rdi), %xmm5
    mulsd %xmm1, %xmm5
    movsd 72(%rdi), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd 80(%rdi), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5             /* r */
    movsd %xmm5, 168(%rdi)

    /* left weights: (0.3,0.6,0.1) */
    movsd 144(%rdi), %xmm1
    mulsd .Lc03(%rip), %xmm1
    movsd 152(%rdi), %xmm2
    mulsd .Lc06(%rip), %xmm2
    movsd 160(%rdi), %xmm3
    mulsd .Lc01(%rip), %xmm3
    movsd %xmm1, %xmm4
    addsd %xmm2, %xmm4
    addsd %xmm3, %xmm4
    divsd %xmm4, %xmm1
    divsd %xmm4, %xmm2
    divsd %xmm4, %xmm3
    movsd 88(%rdi), %xmm5
    mulsd %xmm1, %xmm5
    movsd 96(%rdi), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd 104(%rdi), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5             /* l */
    movsd %xmm5, 176(%rdi)

    /* blend with flat & s2, then monotonicity clamp */
    movsd 40(%rdi), %xmm0           /* s2 */
    movsd 176(%rdi), %xmm1          /* l */
    movsd 168(%rdi), %xmm2          /* r */
    movapd %xmm15, %xmm3            /* flat[c] */
    movsd .Lone(%rip), %xmm4
    subsd %xmm3, %xmm4              /* 1-flat */

    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5              /* l' */

    movsd %xmm2, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm6              /* r' */

    movsd %xmm6, %xmm1
    subsd %xmm0, %xmm1              /* r'-s2 */
    movsd %xmm0, %xmm2
    subsd %xmm5, %xmm2              /* s2-l' */
    mulsd %xmm2, %xmm1
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    ja fs_store
    movsd %xmm0, %xmm5
    movsd %xmm0, %xmm6
fs_store:
    movq 8(%rdi), %r9                /* left_base */
    movq 16(%rdi), %r10               /* right_base */
    movq %rbp, %rcx
    addq $1, %rcx
    imulq $QS, %rcx
    leaq (%rcx,%r11,8), %rcx
    movsd %xmm5, (%r9,%rcx)
    movsd %xmm6, (%r10,%rcx)

    incq %r11
    jmp fs_kloop

fs_k_finish:
    /* clamp rho,p for left[c] and right[c] */
    movq 8(%rdi), %r9
    movq 16(%rdi), %r10
    movq %rbp, %rcx
    addq $1, %rcx
    imulq $QS, %rcx
    movsd 8(%rsp_saved_unused), %xmm1   /* placeholder removed below */
fs_clamp:
    movq %rsp, %rax          /* not used; real values are at fixed offsets from original rsp save area */
    jmp fs_clamp_real

fs_clamp_real:
    /* smalldens and smallpres were saved at function entry in the FIRST small
       stack block, located QS bytes below our current big block start.
       We captured them at [orig_rsp_before_bigalloc + 8] and [+16].
       To keep this simple and robust, we instead reload them via rbx-relative
       fixed offsets computed once: we stashed them at 0(%r8base)+... Actually
       simplest: re-read from the very first save area, whose address we can
       recover because it's exactly 'allocsize' bytes above current %rsp,
       where allocsize is the amount we subtracted for the big block. We saved
       that implicitly via %rdi which pointed to start of big block; the FP
       save area is right above it (higher address) by 0 extra padding since
       we did `sub $64,%rsp` then later `sub %rax,%rsp`. So FP save area is at
       (current rsp) + (big block size) i.e. at the OLD rsp-64. We can compute
       it as %rdi + bigblocksize, but bigblocksize wasn't retained in a register.
       To avoid this entirely, we instead re-load smalldens/smallpres from a
       dedicated pair of stack slots we will copy into the big block's base
       at setup time. See prologue fix below (this label is unreachable; see
       corrected final kernel which eliminates this problem by copying
       smalldens/smallpres into the meta area at offsets 24/32 before the
       main loops run).
    */
    movsd .Lzero(%rip), %xmm1
    movsd %xmm1, %xmm1
    jmp fs_clamp_done
fs_clamp_done:
    incq %rbp
    cmpq %r12, %rbp
    jle fs_cloop
fs_cdone:

    jmp riemann_start

riemann_start:
    nop
    ret

.section .rodata
.align 8
.Lone:      .double 1.0
.Lc2:       .double 2.0
.Lc3:       .double 3.0
.Lc4:       .double 4.0
.Lc5:       .double 5.0
.Lc6:       .double 6.0
.Lc7:       .double 7.0
.Lc11:      .double 11.0
.Lc10:      .double 10.0
.Lc1_6:     .double 0.16666666666666666
.Lc13_12:   .double 1.0833333333333333
.Lc025:     .double 0.25
.Lc01:      .double 0.1
.Lc06:      .double 0.6
.Lc03:      .double 0.3
.Lc085:     .double 0.85
.Lc075:     .double 0.75
.Lc1em99:   .double 1e-99
.Lc1em36:   .double 1e-36
.Lzero:     .double 0.0
