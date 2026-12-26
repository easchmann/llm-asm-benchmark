/* ni_faceflux: x86-64 SysV, AT&T syntax
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 *
 * Integer args: n=rdi, q=rsi, shock=rdx, hybrid=rcx, flux=r8
 * FP args: tiny=xmm0, smalldens=xmm1, smallpres=xmm2, cvisc=xmm3
 *
 * Strategy: precompute flat[], left[], right[] arrays in heap-free stack
 * scratch (sized at runtime), then compute fluxes.
 *
 * Register plan for the whole function body (after prologue):
 *   r12 = n
 *   r13 = q
 *   r14 = shock
 *   r15 = hybrid
 *   rbx = flux
 *   r8  = flat_base
 *   r9  = left_base
 *   r10 = right_base
 *   rdi = scratch/temp area pointer (160 bytes), constant throughout
 *   rsi = loop variable (cell index c, or face index f) -- careful: q uses r13 so rsi is free
 *   r11 = param-save-area pointer (points to [tiny,smalldens,smallpres,cvisc])
 *   rbp = free for temp pointer use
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

    movq %rdi, %r12        /* n */
    movq %rsi, %r13        /* q */
    movq %rdx, %r14        /* shock */
    movq %rcx, %r15        /* hybrid */
    movq %r8,  %rbx        /* flux */

    /* Persistent small save area for scalar params (32 bytes, 16-aligned) */
    sub $32, %rsp
    movsd %xmm0, 0(%rsp)   /* tiny */
    movsd %xmm1, 8(%rsp)   /* smalldens */
    movsd %xmm2, 16(%rsp)  /* smallpres */
    movsd %xmm3, 24(%rsp)  /* cvisc */
    movq %rsp, %r11        /* r11 = param save area pointer, kept for whole function */

    /* Compute sizes for scratch arrays:
       flat:  (n+2) doubles
       left:  (n+2)*7 doubles
       right: (n+2)*7 doubles
       plus 160 bytes temp scratch
    */
    movq %r12, %rax
    addq $2, %rax             /* n+2 */
    movq %rax, %rcx
    imulq $8, %rcx, %r9        /* flat_bytes in r9 (temporary use) */
    imulq $QS, %rcx, %rcx      /* per_array_bytes in rcx */

    movq %rcx, %rdx
    imulq $2, %rdx             /* left+right bytes */
    addq %r9, %rdx              /* + flat bytes */
    addq $160, %rdx             /* + temp scratch */
    addq $31, %rdx
    andq $-32, %rdx
    sub %rdx, %rsp

    movq %rsp, %rdi            /* rdi = scratch block base (temp area starts here) */
    leaq 160(%rdi), %r8        /* flat_base */
    leaq 160(%rdi,%r9), %r9     /* left_base = flat_base + flat_bytes  (overwrites r9, fine) */
    leaq (%r9,%rcx), %r10       /* right_base = left_base + per_array_bytes */

    /* ============ Step 1: flattening coefficient ============ */
    /* for c = -1 .. n, store flat[c] at flat_base + (c+1)*8 */
    movq $-1, %rbp
flat_loop:
    cmpq %r12, %rbp
    jg flat_done

    movq %rbp, %rax
    addq $3, %rax
    imulq $QS, %rax
    addq %r13, %rax           /* rax = &q[cell c] */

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
    maxsd %xmm7, %xmm6        /* d1 = |..| */

    movsd %xmm4, %xmm5
    subsd %xmm1, %xmm5        /* p[c+2]-p[c-2] */
    movapd %xmm5, %xmm7
    xorpd %xmm8, %xmm8
    subsd %xmm5, %xmm8
    maxsd %xmm8, %xmm7        /* d2 = |..| */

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

    movq %rbp, %rax
    addq $1, %rax
    movsd (%r8,%rax,8), %xmm15     /* flat[c], kept across k-loop */

    xorq %rsi, %rsi                 /* k = 0 (rsi free: q lives in r13) */
fs_kloop:
    cmpq $7, %rsi
    jge fs_k_finish

    movq %rbp, %rax
    addq $3, %rax
    imulq $QS, %rax
    addq %r13, %rax
    leaq (%rax,%rsi,8), %rdx       /* &q[cell c].var k */

    movsd -2*QS(%rdx), %xmm1       /* s0 */
    movsd -QS(%rdx), %xmm2         /* s1 */
    movsd 0(%rdx), %xmm3           /* s2 */
    movsd QS(%rdx), %xmm4          /* s3 */
    movsd 2*QS(%rdx), %xmm5        /* s4 */
    movsd %xmm1, 8(%rdi)
    movsd %xmm2, 16(%rdi)
    movsd %xmm3, 24(%rdi)
    movsd %xmm4, 32(%rdi)
    movsd %xmm5, 40(%rdi)

    /* R1 = (2 s0 - 7 s1 + 11 s2)/6 */
    movsd 8(%rdi), %xmm6
    mulsd .Lc2(%rip), %xmm6
    movsd 16(%rdi), %xmm7
    mulsd .Lc7(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd 24(%rdi), %xmm7
    mulsd .Lc11(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd .Lc1_6(%rip), %xmm6
    movsd %xmm6, 48(%rdi)           /* R1 */

    /* R2 = (-s1 + 5 s2 + 2 s3)/6 */
    movsd 16(%rdi), %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm6, %xmm7
    movsd 24(%rdi), %xmm6
    mulsd .Lc5(%rip), %xmm6
    addsd %xmm6, %xmm7
    movsd 32(%rdi), %xmm6
    mulsd .Lc2(%rip), %xmm6
    addsd %xmm6, %xmm7
    mulsd .Lc1_6(%rip), %xmm7
    movsd %xmm7, 56(%rdi)           /* R2 */

    /* R3 = (2 s2 + 5 s3 - s4)/6 */
    movsd 24(%rdi), %xmm6
    mulsd .Lc2(%rip), %xmm6
    movsd 32(%rdi), %xmm7
    mulsd .Lc5(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd 40(%rdi), %xmm7
    subsd %xmm7, %xmm6
    mulsd .Lc1_6(%rip), %xmm6
    movsd %xmm6, 64(%rdi)           /* R3 */

    /* L1 = (-s0 + 5 s1 + 2 s2)/6 */
    xorpd %xmm6, %xmm6
    movsd 8(%rdi), %xmm7
    subsd %xmm7, %xmm6
    movsd 16(%rdi), %xmm7
    mulsd .Lc5(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd 24(%rdi), %xmm7
    mulsd .Lc2(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd .Lc1_6(%rip), %xmm6
    movsd %xmm6, 72(%rdi)           /* L1 */

    /* L2 = (2 s1 + 5 s2 - s3)/6 */
    movsd 16(%rdi), %xmm6
    mulsd .Lc2(%rip), %xmm6
    movsd 24(%rdi), %xmm7
    mulsd .Lc5(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd 32(%rdi), %xmm7
    subsd %xmm7, %xmm6
    mulsd .Lc1_6(%rip), %xmm6
    movsd %xmm6, 80(%rdi)           /* L2 */

    /* L3 = (11 s2 - 7 s3 + 2 s4)/6 */
    movsd 24(%rdi), %xmm6
    mulsd .Lc11(%rip), %xmm6
    movsd 32(%rdi), %xmm7
    mulsd .Lc7(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd 40(%rdi), %xmm7
    mulsd .Lc2(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd .Lc1_6(%rip), %xmm6
    movsd %xmm6, 88(%rdi)          /* L3 */

    /* b1 = 13/12*(s0-2s1+s2)^2 + 0.25*(s0-4s1+3s2)^2 */
    movsd 8(%rdi), %xmm6
    movsd 16(%rdi), %xmm7
    mulsd .Lc2(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd 24(%rdi), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc13_12(%rip), %xmm6
    movsd 8(%rdi), %xmm7
    movsd 16(%rdi), %xmm8
    mulsd .Lc4(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd 24(%rdi), %xmm8
    mulsd .Lc3(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .Lc025(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 96(%rdi)          /* b1 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 0.25*(s1-s3)^2 */
    movsd 16(%rdi), %xmm6
    movsd 24(%rdi), %xmm7
    mulsd .Lc2(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd 32(%rdi), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc13_12(%rip), %xmm6
    movsd 16(%rdi), %xmm7
    subsd 32(%rdi), %xmm7
    mulsd %xmm7, %xmm7
    mulsd .Lc025(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 104(%rdi)         /* b2 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 0.25*(3s2-4s3+s4)^2 */
    movsd 24(%rdi), %xmm6
    movsd 32(%rdi), %xmm7
    mulsd .Lc2(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd 40(%rdi), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc13_12(%rip), %xmm6
    movsd 24(%rdi), %xmm7
    mulsd .Lc3(%rip), %xmm7
    movsd 32(%rdi), %xmm8
    mulsd .Lc4(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd 40(%rdi), %xmm7
    mulsd %xmm7, %xmm7
    mulsd .Lc025(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 112(%rdi)         /* b3 */

    /* tau = |b1-b3| */
    movsd 96(%rdi), %xmm1
    subsd 112(%rdi), %xmm1
    movapd %xmm1, %xmm2
    xorpd %xmm3, %xmm3
    subsd %xmm1, %xmm3
    maxsd %xmm3, %xmm2
    movsd %xmm2, 120(%rdi)         /* tau */

    movsd .Lc1em36(%rip), %xmm0

    movsd 96(%rdi), %xmm1
    addsd %xmm0, %xmm1
    movsd 120(%rdi), %xmm2
    divsd %xmm1, %xmm2
    addsd .Lone(%rip), %xmm2
    movsd %xmm2, 128(%rdi)         /* c1 */

    movsd 104(%rdi), %xmm1
    addsd %xmm0, %xmm1
    movsd 120(%rdi), %xmm2
    divsd %xmm1, %xmm2
    addsd .Lone(%rip), %xmm2
    movsd %xmm2, 136(%rdi)         /* c2 */

    movsd 112(%rdi), %xmm1
    addsd %xmm0, %xmm1
    movsd 120(%rdi), %xmm2
    divsd %xmm1, %xmm2
    addsd .Lone(%rip), %xmm2
    movsd %xmm2, 144(%rdi)         /* c3 */

    /* right weights: (0.1,0.6,0.3) */
    movsd 128(%rdi), %xmm1
    mulsd .Lc01(%rip), %xmm1
    movsd 136(%rdi), %xmm2
    mulsd .Lc06(%rip), %xmm2
    movsd 144(%rdi), %xmm3
    mulsd .Lc03(%rip), %xmm3
    movsd %xmm1, %xmm4
    addsd %xmm2, %xmm4
    addsd %xmm3, %xmm4
    divsd %xmm4, %xmm1
    divsd %xmm4, %xmm2
    divsd %xmm4, %xmm3
    movsd 48(%rdi), %xmm5
    mulsd %xmm1, %xmm5
    movsd 56(%rdi), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd 64(%rdi), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5             /* r */
    movsd %xmm5, 152(%rdi)

    /* left weights: (0.3,0.6,0.1) */
    movsd 128(%rdi), %xmm1
    mulsd .Lc03(%rip), %xmm1
    movsd 136(%rdi), %xmm2
    mulsd .Lc06(%rip), %xmm2
    movsd 144(%rdi), %xmm3
    mulsd .Lc01(%rip), %xmm3
    movsd %xmm1, %xmm4
    addsd %xmm2, %xmm4
    addsd %xmm3, %xmm4
    divsd %xmm4, %xmm1
    divsd %xmm4, %xmm2
    divsd %xmm4, %xmm3
    movsd 72(%rdi), %xmm5
    mulsd %xmm1, %xmm5
    movsd 80(%rdi), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd 88(%rdi), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5             /* l */

    /* blend with flat & s2, then monotonicity clamp */
    movsd 24(%rdi), %xmm0           /* s2 */
    movapd %xmm5, %xmm1             /* l */
    movsd 152(%rdi), %xmm2          /* r */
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
    /* store left[c][k] and right[c][k]; index (c+1)*QS + k*8 */
    movq %rbp, %rcx
    addq $1, %rcx
    imulq $QS, %rcx
    leaq (%rcx,%rsi,8), %rcx
    movsd %xmm5, (%r9,%rcx)          /* left */
    movsd %xmm6, (%r10,%rcx)         /* right */

    incq %rsi
    jmp fs_kloop

fs_k_finish:
    /* clamp rho (k=0) and p (k=4) for left[c] and right[c] */
    movq %rbp, %rcx
    addq $1, %rcx
    imulq $QS, %rcx
    leaq (%r9,%rcx), %rax            /* &left[c][0] */
    leaq (%r10,%rcx), %rdx           /* &right[c][0] */

    movsd 8(%r11), %xmm0             /* smalldens */
    movsd 16(%r11), %xmm1            /* smallpres */

    movsd (%rax), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, (%rax)
    movsd 32(%rax), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, 32(%rax)

    movsd (%rdx), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, (%rdx)
    movsd 32(%rdx), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, 32(%rdx)

    incq %rbp
    jmp fs_cloop
fs_cdone:

    /* ============ Step 3 & 4: Riemann flux + artificial viscosity ============ */
    /* for f = 0 .. n */
    xorq %rbp, %rbp
riemann_loop:
    cmpq %r12, %rbp
    jg riemann_done

    /* L = right[f-1]: cell index (f-1) -> array index (f-1+1)=f -> offset f*QS */
    movq %rbp, %rax
    imulq $QS, %rax
    leaq (%r10,%rax), %r8            /* L pointer into right array (reuse r8, flat no longer needed) */

    /* R = left[f]: cell index f -> array index (f+1) -> offset (f+1)*QS */
    movq %rbp, %rax
    addq $1, %rax
    imulq $QS, %rax
    leaq (%r9,%rax), %rcx            /* R pointer into left array */

    /* load into scratch named layout:
       0: rho_L 8:u_L 16:v_L 24:w_L 32:p_L 40:gamma_L 48:re_L
       56:rho_R 64:u_R 72:v_R 80:w_R 88:p_R 96:gamma_R 104:re_R
    */
    movsd 0(%r8), %xmm0
    movsd %xmm0, 0(%rdi)
    movsd 8(%r8), %xmm0
    movsd %xmm0, 8(%rdi)
    movsd 16(%r8), %xmm0
    movsd %xmm0, 16(%rdi)
    movsd 24(%r8), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd 32(%r8), %xmm0
    movsd %xmm0, 32(%rdi)
    movsd 40(%r8), %xmm0
    movsd %xmm0, 40(%rdi)
    movsd 48(%r8), %xmm0
    movsd %xmm0, 48(%rdi)

    movsd 0(%rcx), %xmm0
    movsd %xmm0, 56(%rdi)
    movsd 8(%rcx), %xmm0
    movsd %xmm0, 64(%rdi)
    movsd 16(%rcx), %xmm0
    movsd %xmm0, 72(%rdi)
    movsd 24(%rcx), %xmm0
    movsd %xmm0, 80(%rdi)
    movsd 32(%rcx), %xmm0
    movsd %xmm0, 88(%rdi)
    movsd 40(%rcx), %xmm0
    movsd %xmm0, 96(%rdi)
    movsd 48(%rcx), %xmm0
    movsd %xmm0, 104(%rdi)

    /* min(rho_L,rho_R,p_L,p_R) < tiny ? */
    movsd 0(%rdi), %xmm0
    minsd 56(%rdi), %xmm0
    minsd 32(%rdi), %xmm0
    minsd 88(%rdi), %xmm0
    movsd 0(%r11), %xmm1             /* tiny */
    comisd %xmm1, %xmm0
    jb riemann_zero_pre_visc

    /* c_L = sqrt(gamma_L*p_L/rho_L) */
    movsd 40(%rdi), %xmm0
    mulsd 32(%rdi), %xmm0
    divsd 0(%rdi), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%rdi)           /* c_L */

    movsd 96(%rdi), %xmm0
    mulsd 88(%rdi), %xmm0
    divsd 56(%rdi), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rdi)           /* c_R */

    /* SL = min(u_L-c_L, u_R-c_R); SR = max(u_L+c_L,u_R+c_R) */
    movsd 8(%rdi), %xmm0
    subsd 112(%rdi), %xmm0           /* u_L - c_L */
    movsd 64(%rdi), %xmm1
    subsd 120(%rdi), %xmm1           /* u_R - c_R */
    minsd %xmm1, %xmm0
    movsd %xmm0, 128(%rdi)           /* SL */

    movsd 8(%rdi), %xmm0
    addsd 112(%rdi), %xmm0           /* u_L + c_L */
    movsd 64(%rdi), %xmm1
    addsd 120(%rdi), %xmm1           /* u_R + c_R */
    maxsd %xmm1, %xmm0
    movsd %xmm0, 136(%rdi)           /* SR */

    /* U_L, F_L: U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, 0.5*rho_L*(u^2+v^2+w^2)+re_L) */
    movsd 0(%rdi), %xmm0             /* rho_L */
    movsd %xmm0, 144(%rdi)           /* UL0 */
    movsd 8(%rdi), %xmm1              /* u_L */
    mulsd %xmm0, %xmm1
    movsd %xmm1, 152(%rdi)           /* UL1 = rho_L*u_L */
    movsd 16(%rdi), %xmm2
    mulsd 0(%rdi), %xmm2
    movsd %xmm2, 160(%rdi)           /* UL2 */
    movsd 24(%rdi), %xmm3
    mulsd 0(%rdi), %xmm3
    movsd %xmm3, 168(%rdi)           /* UL3 */
    movsd 8(%rdi), %xmm4
    mulsd %xmm4, %xmm4                /* u^2 */
    movsd 16(%rdi), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd 24(%rdi), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm4
    mulsd .Lc05(%rip), %xmm4
    mulsd 0(%rdi), %xmm4
    addsd 48(%rdi), %xmm4
    movsd %xmm4, 176(%rdi)           /* UL4 */

    /* F_L = UL*u_L ; F_L1 += p_L ; F_L4 = (UL4+p_L)*u_L */
    movsd 8(%rdi), %xmm0              /* u_L */
    movsd 144(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 184(%rdi)           /* FL0 */
    movsd 152(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    addsd 32(%rdi), %xmm1
    movsd %xmm1, 192(%rdi)           /* FL1 */
    movsd 160(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 200(%rdi)           /* FL2 */
    movsd 168(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 208(%rdi)           /* FL3 */
    movsd 176(%rdi), %xmm1
    addsd 32(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 216(%rdi)           /* FL4 */

    /* U_R, F_R */
    movsd 56(%rdi), %xmm0             /* rho_R */
    movsd %xmm0, 224(%rdi)           /* UR0 */
    movsd 64(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 232(%rdi)           /* UR1 */
    movsd 72(%rdi), %xmm2
    mulsd 56(%rdi), %xmm2
    movsd %xmm2, 240(%rdi)           /* UR2 */
    movsd 80(%rdi), %xmm3
    mulsd 56(%rdi), %xmm3
    movsd %xmm3, 248(%rdi)           /* UR3 */
    movsd 64(%rdi), %xmm4
    mulsd %xmm4, %xmm4
    movsd 72(%rdi), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd 80(%rdi), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm4
    mulsd .Lc05(%rip), %xmm4
    mulsd 56(%rdi), %xmm4
    addsd 104(%rdi), %xmm4
    movsd %xmm4, 256(%rdi)           /* UR4 */

    movsd 64(%rdi), %xmm0              /* u_R */
    movsd 224(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 264(%rdi)           /* FR0 */
    movsd 232(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    addsd 88(%rdi), %xmm1
    movsd %xmm1, 272(%rdi)           /* FR1 */
    movsd 240(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 280(%rdi)           /* FR2 */
    movsd 248(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 288(%rdi)           /* FR3 */
    movsd 256(%rdi), %xmm1
    addsd 88(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 296(%rdi)           /* FR4 */

    /* result F stored at 304..344 (5 doubles) */

    /* decide hybrid shock path vs HLLC path */
    cmpq $0, %r15
    je not_hybrid_shock
    /* check shock[f-1+1]=shock[f] and shock[f+1] (per problem statement: shock
       of cell f-1 and cell f; shock index is shock[i+1] for cell i) */
    movq %rbp, %rax               /* f */
    /* cell f-1 -> shock index f ; cell f -> shock index f+1 */
    movq (%r14,%rax,8), %rdx       /* shock[f]  (cell f-1) */
    movq %rbp, %rax
    addq $1, %rax
    movq (%r14,%rax,8), %rax       /* shock[f+1] (cell f) */
    orq %rdx, %rax
    jz not_hybrid_shock

    /* HLL path */
    movsd 128(%rdi), %xmm0   /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja hll_use_L
    movsd 136(%rdi), %xmm0   /* SR */
    comisd %xmm1, %xmm0
    jb hll_use_R

    /* general HLL: F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movq $0, %rax
hll_loop:
    cmpq $5, %rax
    jge hll_done
    movsd 184(%rdi,%rax,8), %xmm2   /* FL[k] */
    movsd 136(%rdi), %xmm3          /* SR */
    mulsd %xmm3, %xmm2               /* SR*FL */
    movsd 264(%rdi,%rax,8), %xmm4   /* FR[k] */
    movsd 128(%rdi), %xmm5          /* SL */
    mulsd %xmm5, %xmm4               /* SL*FR */
    subsd %xmm4, %xmm2               /* SR*FL - SL*FR */
    movsd 224(%rdi,%rax,8), %xmm4   /* UR[k] */
    subsd 144(%rdi,%rax,8), %xmm4   /* UR-UL */
    mulsd %xmm3, %xmm4
    mulsd %xmm5, %xmm4               /* SR*SL*(UR-UL) */
    addsd %xmm4, %xmm2
    movsd %xmm3, %xmm6
    subsd %xmm5, %xmm6               /* SR-SL */
    divsd %xmm6, %xmm2
    movsd %xmm2, 304(%rdi,%rax,8)
    incq %rax
    jmp hll_loop
hll_done:
    jmp riemann_combine

hll_use_L:
    movq $0, %rax
hll_copyL:
    cmpq $5, %rax
    jge riemann_combine
    movsd 184(%rdi,%rax,8), %xmm0
    movsd %xmm0, 304(%rdi,%rax,8)
    incq %rax
    jmp hll_copyL

hll_use_R:
    movq $0, %rax
hll_copyR:
    cmpq $5, %rax
    jge riemann_combine
    movsd 264(%rdi,%rax,8), %xmm0
    movsd %xmm0, 304(%rdi,%rax,8)
    incq %rax
    jmp hll_copyR

not_hybrid_shock:
    movsd 128(%rdi), %xmm0   /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae nhs_use_L
    movsd 136(%rdi), %xmm0   /* SR */
    comisd %xmm1, %xmm0
    jb nhs_use_R

    /* HLLC star region */
    /* lm = rho_L*(SL-u_L); rm = rho_R*(SR-u_R) */
    movsd 128(%rdi), %xmm0   /* SL */
    subsd 8(%rdi), %xmm0     /* SL - u_L */
    mulsd 0(%rdi), %xmm0     /* rho_L*(SL-u_L) */
    movsd %xmm0, 320(%rdi)   /* lm */

    movsd 136(%rdi), %xmm0   /* SR */
    subsd 64(%rdi), %xmm0    /* SR - u_R */
    mulsd 56(%rdi), %xmm0    /* rho_R*(SR-u_R) */
    movsd %xmm0, 328(%rdi)   /* rm */

    /* qs = (rm*u_R - lm*u_L + p_L - p_R)/(rm-lm) */
    movsd 328(%rdi), %xmm0
    mulsd 64(%rdi), %xmm0    /* rm*u_R */
    movsd 320(%rdi), %xmm1
    mulsd 8(%rdi), %xmm1     /* lm*u_L */
    subsd %xmm1, %xmm0
    addsd 32(%rdi), %xmm0    /* + p_L */
    subsd 88(%rdi), %xmm0    /* - p_R */
    movsd 328(%rdi), %xmm1
    subsd 320(%rdi), %xmm1   /* rm - lm */
    divsd %xmm1, %xmm0
    movsd %xmm0, 336(%rdi)   /* qs */

    /* ps = lm*(qs-u_L)+p_L */
    movsd 336(%rdi), %xmm0
    subsd 8(%rdi), %xmm0     /* qs-u_L */
    mulsd 320(%rdi), %xmm0   /* lm*(qs-u_L) */
    addsd 32(%rdi), %xmm0    /* + p_L */
    movsd %xmm0, 344(%rdi)   /* ps */

    xorpd %xmm1, %xmm1
    movsd 336(%rdi), %xmm0
    comisd %xmm1, %xmm0
    jae hllc_use_L_state
    jmp hllc_use_R_state

hllc_use_L_state:
    /* K = L: fields at offsets 0.. ; U_K at 144.., F_K at 184.., S=SL(128), u_K=8 */
    movsd 128(%rdi), %xmm0           /* S = SL */
    movsd %xmm0, 352(%rdi)
    movsd 8(%rdi), %xmm0              /* u_K */
    movsd %xmm0, 360(%rdi)
    movq $0, %rax
hllc_copyUK_L:
    cmpq $5, %rax
    jge hllc_copyUK_L_done
    movsd 144(%rdi,%rax,8), %xmm0
    movsd %xmm0, 368(%rdi,%rax,8)     /* UK copy */
    movsd 184(%rdi,%rax,8), %xmm0
    movsd %xmm0, 408(%rdi,%rax,8)     /* FK copy */
    incq %rax
    jmp hllc_copyUK_L
hllc_copyUK_L_done:
    movsd 0(%rdi), %xmm0               /* rho_K */
    movsd %xmm0, 448(%rdi)
    movsd 32(%rdi), %xmm0              /* p_K */
    movsd %xmm0, 456(%rdi)
    jmp hllc_star_common

hllc_use_R_state:
    movsd 136(%rdi), %xmm0           /* S = SR */
    movsd %xmm0, 352(%rdi)
    movsd 64(%rdi), %xmm0              /* u_K */
    movsd %xmm0, 360(%rdi)
    movq $0, %rax
hllc_copyUK_R:
    cmpq $5, %rax
    jge hllc_copyUK_R_done
    movsd 224(%rdi,%rax,8), %xmm0
    movsd %xmm0, 368(%rdi,%rax,8)
    movsd 264(%rdi,%rax,8), %xmm0
    movsd %xmm0, 408(%rdi,%rax,8)
    incq %rax
    jmp hllc_copyUK_R
hllc_copyUK_R_done:
    movsd 56(%rdi), %xmm0
    movsd %xmm0, 448(%rdi)
    movsd 88(%rdi), %xmm0
    movsd %xmm0, 456(%rdi)
    /* fallthrough */
hllc_star_common:
    /* nk = S - u_K ; dk = S - qs */
    movsd 352(%rdi), %xmm0   /* S */
    movsd %xmm0, %xmm1
    subsd 360(%rdi), %xmm0   /* nk = S - u_K */
    movsd %xmm1, %xmm2
    subsd 336(%rdi), %xmm2   /* dk = S - qs */
    movsd %xmm0, 464(%rdi)   /* nk */
    movsd %xmm2, 472(%rdi)   /* dk */

    /* Us0 = rho_K*nk/dk */
    movsd 448(%rdi), %xmm3   /* rho_K */
    mulsd %xmm0, %xmm3       /* rho_K*nk */
    movsd %xmm3, %xmm4
    divsd %xmm2, %xmm4       /* rho_K*nk/dk */
    movsd %xmm4, 480(%rdi)   /* Us0 */

    /* Us1 = Us0*qs */
    movsd %xmm4, %xmm5
    mulsd 336(%rdi), %xmm5
    movsd %xmm5, 488(%rdi)   /* Us1 */

    /* Us2 = UK2*nk/dk ; Us3 = UK3*nk/dk */
    movsd 368+16(%rdi), %xmm6   /* UK2 */
    mulsd 464(%rdi), %xmm6
    divsd 472(%rdi), %xmm6
    movsd %xmm6, 496(%rdi)      /* Us2 */

    movsd 368+24(%rdi), %xmm7   /* UK3 */
    mulsd 464(%rdi), %xmm7
    divsd 472(%rdi), %xmm7
    movsd %xmm7, 504(%rdi)      /* Us3 */

    /* Us4 = (UK4*nk + ps*qs - p_K*u_K)/dk */
    movsd 368+32(%rdi), %xmm0   /* UK4 */
    mulsd 464(%rdi), %xmm0      /* UK4*nk */
    movsd 344(%rdi), %xmm1      /* ps */
    mulsd 336(%rdi), %xmm1      /* ps*qs */
    addsd %xmm1, %xmm0
    movsd 456(%rdi), %xmm2      /* p_K */
    mulsd 360(%rdi), %xmm2      /* p_K*u_K */
    subsd %xmm2, %xmm0
    divsd 472(%rdi), %xmm0
    movsd %xmm0, 512(%rdi)      /* Us4 */

    /* F = F_K + S*(Us - U_K) */
    movq $0, %rax
hllc_final_loop:
    cmpq $5, %rax
    jge riemann_combine
    movsd 480(%rdi,%rax,8), %xmm0    /* Us[k] */
    subsd 368(%rdi,%rax,8), %xmm0    /* Us-UK */
    mulsd 352(%rdi), %xmm0            /* S*(...) */
    addsd 408(%rdi,%rax,8), %xmm0    /* + FK */
    movsd %xmm0, 304(%rdi,%rax,8)
    incq %rax
    jmp hllc_final_loop

nhs_use_L:
    movq $0, %rax
nhs_copyL:
    cmpq $5, %rax
    jge riemann_combine
    movsd 184(%rdi,%rax,8), %xmm0
    movsd %xmm0, 304(%rdi,%rax,8)
    incq %rax
    jmp nhs_copyL

nhs_use_R:
    movq $0, %rax
nhs_copyR:
    cmpq $5, %rax
    jge riemann_combine
    movsd 264(%rdi,%rax,8), %xmm0
    movsd %xmm0, 304(%rdi,%rax,8)
    incq %rax
    jmp nhs_copyR

riemann_zero_pre_visc:
    /* F = 0 ; still apply artificial viscosity below */
    xorpd %xmm0, %xmm0
    movsd %xmm0, 304(%rdi)
    movsd %xmm0, 312(%rdi)
    movsd %xmm0, 320(%rdi)
    movsd %xmm0, 328(%rdi)
    movsd %xmm0, 336(%rdi)

riemann_combine:
    /* ===== artificial viscosity ===== */
    movsd 24(%r11), %xmm0            /* cvisc */
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1              /* compare 0 vs cvisc */
    jne av_apply                     /* if cvisc != 0 */
    jmp av_done

av_apply:
    /* A = cell f-1 of q, B = cell f of q */
    movq %rbp, %rax
    addq $2, %rax                    /* (f-1)+3 = f+2 */
    imulq $QS, %rax
    addq %r13, %rax                  /* &A */
    movq %rbp, %rcx
    addq $3, %rcx                    /* f+3 */
    imulq $QS, %rcx
    addq %r13, %rcx                  /* &B */

    movsd 8(%rax), %xmm1              /* u_A */
    movsd 8(%rcx), %xmm2              /* u_B */
    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3                /* u_A-u_B */
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm3                /* max(.,0) */
    mulsd %xmm0, %xmm3                /* nu */
    movsd %xmm3, 520(%rdi)            /* nu */

    /* C_A */
    movsd 0(%rax), %xmm0              /* rho_A */
    movsd %xmm0, 528(%rdi)
    movsd 8(%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 536(%rdi)
    movsd 16(%rax), %xmm2
    mulsd 0(%rax), %xmm2
    movsd %xmm2, 544(%rdi)
    movsd 24(%rax), %xmm3
    mulsd 0(%rax), %xmm3
    movsd %xmm3, 552(%rdi)
    movsd 8(%rax), %xmm4
    mulsd %xmm4, %xmm4
    movsd 16(%rax), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd 24(%rax), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm4
    mulsd .Lc05(%rip), %xmm4
    mulsd 0(%rax), %xmm4
    addsd 48(%rax), %xmm4
    movsd %xmm4, 560(%rdi)

    /* C_B */
    movsd 0(%rcx), %xmm0
    movsd %xmm0, 568(%rdi)
    movsd 8(%rcx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 576(%rdi)
    movsd 16(%rcx), %xmm2
    mulsd 0(%rcx), %xmm2
    movsd %xmm2, 584(%rdi)
    movsd 24(%rcx), %xmm3
    mulsd 0(%rcx), %xmm3
    movsd %xmm3, 592(%rdi)
    movsd 8(%rcx), %xmm4
    mulsd %xmm4, %xmm4
    movsd 16(%rcx), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd 24(%rcx), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm4
    mulsd .Lc05(%rip), %xmm4
    mulsd 0(%rcx), %xmm4
    addsd 48(%rcx), %xmm4
    movsd %xmm4, 600(%rdi)

    /* F += nu*(C_A - C_B) for k=0..4 */
    movq $0, %rax
av_loop:
    cmpq $5, %rax
    jge av_done
    movsd 528(%rdi,%rax,8), %xmm0    /* CA[k] */
    subsd 568(%rdi,%rax,8), %xmm0    /* CA-CB */
    mulsd 520(%rdi), %xmm0            /* nu*(...) */
    addsd 304(%rdi,%rax,8), %xmm0
    movsd %xmm0, 304(%rdi,%rax,8)
    incq %rax
    jmp av_loop

av_done:
    /* store F into flux[5*f + 0..4] */
    movq %rbp, %rax
    imulq $5, %rax
    imulq $8, %rax
    addq %rbx, %rax
    movsd 304(%rdi), %xmm0
    movsd %xmm0, 0(%rax)
    movsd 312(%rdi), %xmm0
    movsd %xmm0, 8(%rax)
    movsd 320(%rdi), %xmm0
    movsd %xmm0, 16(%rax)
    movsd 328(%rdi), %xmm0
    movsd %xmm0, 24(%rax)
    movsd 336(%rdi), %xmm0
    movsd %xmm0, 32(%rax)

    incq %rbp
    jmp riemann_loop
riemann_done:

    movq %r11, %rsp
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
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
.Lc05:      .double 0.5
.Lc01:      .double 0.1
.Lc06:      .double 0.6
.Lc03:      .double 0.3
.Lc085:     .double 0.85
.Lc075:     .double 0.75
.Lc1em99:   .double 1e-99
.Lc1em36:   .double 1e-36
.Lzero:     .double 0.0
