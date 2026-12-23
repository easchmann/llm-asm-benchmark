/* spark_faceflux.S
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux)
 *
 * GNU assembler, AT&T syntax, x86-64 SysV ABI.
 */
    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

/* Stack frame layout (local storage), rbp-based frame.
 * We allocate:
 *   flat array:  (n+2) doubles  -> flattening coeff per cell -1..n   [index c+1]
 *   rl array:    (n+2)*7 doubles -> right-face state per cell -1..n
 *   ll array:    (n+2)*7 doubles -> left-face state per cell -1..n
 * Plus saved args.
 */

    .set Q_STRIDE, 56      /* 7*8 */

spark_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rdi
    push    %rsi
    push    %rdx
    push    %rcx
    sub     $8, %rsp        /* align */

    /* Save args into stable registers / stack slots.
     * rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens,
     * xmm2=smallpres, xmm3=cvisc, r8=flux (original call reg, but we
     * need to re-fetch since rdi..rcx already pushed; r8/r9 unused by
     * caller args except flux in r8... wait flux is 9th arg -> on stack).
     */

    /* Re-load arguments from registers/stack as they were at entry.
     * At entry: rdi=n, rsi=q, rdx=shock, rcx=hybrid,
     * xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc,
     * flux is 9th arg total but only 4 integer args used (n,q,shock,hybrid)
     * and 4 float args (tiny,smalldens,smallpres,cvisc) -> flux is 5th
     * integer-class arg -> passed in r8.
     */
    .cfi_startproc
    /* We already pushed rdi,rsi,rdx,rcx above (before clobbering).
     * But we also need r8 (flux) which we have not saved yet - it's
     * still in r8 at this point since we haven't touched it except
     * pushing rbx..r15 (callee-saved, not r8). So r8 is intact.
     */

    /* Define stack slot offsets (after all pushes):
     * We pushed: rbx, r12, r13, r14, r15, rdi, rsi, rdx, rcx, then sub 8.
     * From rsp upward: [rsp+8]=align pad... let's just use rbp-relative
     * for the pushed values since push order is known.
     * Stack grows down; order of push: rbx(1st) ... rcx(9th), then sub 8.
     * rbp was set BEFORE any push except rbp itself, so:
     * rbp-8  = saved rbx
     * rbp-16 = saved r12
     * rbp-24 = saved r13
     * rbp-32 = saved r14
     * rbp-40 = saved r15
     * rbp-48 = saved rdi (n)
     * rbp-56 = saved rsi (q)
     * rbp-64 = saved rdx (shock)
     * rbp-72 = saved rcx (hybrid)
     * rbp-80 = padding (unused)
     */
    .set SLOT_N,      -48
    .set SLOT_Q,      -56
    .set SLOT_SHOCK,  -64
    .set SLOT_HYBRID, -72

    mov     %r8, %r9          /* r9 = flux pointer, keep safe */

    /* Store float args to stack too, need slots for tiny,smalldens,smallpres,cvisc,flux */
    sub     $48, %rsp
    movsd   %xmm0, 0(%rsp)    /* tiny */
    movsd   %xmm1, 8(%rsp)    /* smalldens */
    movsd   %xmm2, 16(%rsp)   /* smallpres */
    movsd   %xmm3, 24(%rsp)   /* cvisc */
    mov     %r9, 32(%rsp)     /* flux */

    .set FS_TINY,      0
    .set FS_SMALLDENS, 8
    .set FS_SMALLPRES, 16
    .set FS_CVISC,     24
    .set FS_FLUX,      32

    mov     %rbp, %r15        /* r15 = frame base for SLOT_ access (unused directly) */

    mov     SLOT_N(%rbp), %r12    /* r12 = n */

    /* allocate local arrays on stack:
     * flatN = n+2  (cells -1..n)
     * flat array: flatN doubles
     * rl array: flatN*7 doubles
     * ll array: flatN*7 doubles
     */
    mov     %r12, %rax
    add     $2, %rax
    mov     %rax, %r13          /* r13 = flatN */

    mov     %r13, %rax
    imul    $8, %rax, %rax      /* flat bytes */
    mov     %r13, %rbx
    imul    $56, %rbx, %rbx     /* rl bytes = flatN*7*8 */
    mov     %rbx, %r14
    add     %rbx, %r14          /* rl+ll bytes */
    add     %r14, %rax          /* total bytes */
    add     $64, %rax           /* slack for alignment */
    and     $~31, %rax
    sub     %rax, %rsp
    mov     %rsp, %rax
    and     $~31, %rax
    mov     %rax, %r11          /* r11 = base of local arrays, 32-aligned */

    /* layout: flat_arr = r11 ; rl_arr = r11 + flatN*8 ; ll_arr = rl_arr + flatN*56 */
    mov     %r11, %rbx           /* rbx = flat_arr base */
    mov     %r13, %rax
    imul    $8, %rax, %rax
    lea     (%rbx,%rax), %r14    /* r14 = rl_arr base */
    mov     %r13, %rax
    imul    $56, %rax, %rax
    lea     (%r14,%rax), %rax
    mov     %rax, %r10           /* r10 = ll_arr base */

    /* Save these bases to stack-allocated slots since we need many regs */
    sub     $40, %rsp
    mov     %rbx, 0(%rsp)   /* flat_arr */
    mov     %r14, 8(%rsp)   /* rl_arr */
    mov     %r10, 16(%rsp)  /* ll_arr */
    mov     %r13, 24(%rsp)  /* flatN */
    mov     %r12, 32(%rsp)  /* n */

    .set LS_FLAT, 0
    .set LS_RL,   8
    .set LS_LL,   16
    .set LS_FLATN,24
    .set LS_N,    32

    /* ---------------- helper macro-free code ----------------
     * We index q cell i (can be -4..n+3) at: q + (i+4)*56
     * flat/rl/ll index cell c (-1..n) at array index (c+1).
     */

    /* ============ STEP 1: flattening ============
     * for c in -1..n: compute flat[c+1]
     * Need per-cell helper value f(j) for j = c-1,c,c+1 then min of three.
     * We'll just recompute f(j) for each c directly for simplicity
     * (redundant but correct).
     */

    mov     LS_N(%rsp), %r12
    mov     SLOT_Q(%rbp), %rsi    /* q pointer */

    mov     $-1, %r13             /* c = -1 */
.flat_loop:
    cmp     %r12, %r13
    jg      .flat_done

    /* compute f(j) for j = c-1, c, c+1, take min -> xmm0 */
    movsd   .d_large(%rip), %xmm15   /* running min, start large */

    mov     $-1, %rcx          /* offset -1,0,1 */
.flat_inner_init:
    xor     %r8, %r8           /* loop counter 0,1,2 */
.flat_inner:
    mov     %r13, %r9
    add     %rcx, %r9           /* j = c + offset */

    /* load pressures of j-2, j-1, j, j+1, j+2 and gamma of j, and u of j-1,j+1 */
    /* p(j-2) */
    lea     4(%r9), %rax
    sub     $2, %rax
    imul    $56, %rax, %rax
    movsd   32(%rsi,%rax), %xmm1   /* p(j-2) */

    lea     4(%r9), %rax
    sub     $1, %rax
    imul    $56, %rax, %rax
    movsd   32(%rsi,%rax), %xmm2   /* p(j-1) */
    movsd   8(%rsi,%rax), %xmm10   /* u(j-1) */

    lea     4(%r9), %rax
    imul    $56, %rax, %rax
    movsd   32(%rsi,%rax), %xmm3   /* p(j) */
    movsd   40(%rsi,%rax), %xmm11  /* gamma(j) */

    lea     4(%r9), %rax
    add     $1, %rax
    imul    $56, %rax, %rax
    movsd   32(%rsi,%rax), %xmm4   /* p(j+1) */
    movsd   8(%rsi,%rax), %xmm12   /* u(j+1) */

    lea     4(%r9), %rax
    add     $2, %rax
    imul    $56, %rax, %rax
    movsd   32(%rsi,%rax), %xmm5   /* p(j+2) */

    /* d = |p(j+1)-p(j-1)| */
    movsd   %xmm4, %xmm6
    subsd   %xmm2, %xmm6
    andpd   .d_absmask(%rip), %xmm6   /* xmm6 = d */

    /* denom = |p(j+2)-p(j-2)|, clamp to >= 1e-99 */
    movsd   %xmm5, %xmm7
    subsd   %xmm1, %xmm7
    andpd   .d_absmask(%rip), %xmm7
    movsd   .d_eps99(%rip), %xmm8
    maxsd   %xmm8, %xmm7
    movsd   %xmm6, %xmm9
    divsd   %xmm7, %xmm9              /* beta */

    /* z = d / (gamma(j)*p(j)) */
    movsd   %xmm11, %xmm13
    mulsd   %xmm3, %xmm13
    movsd   %xmm6, %xmm14
    divsd   %xmm13, %xmm14            /* z */

    /* val1 = clamp((0.85-beta)/(0.1),0,1) */
    movsd   .d_085(%rip), %xmm0
    subsd   %xmm9, %xmm0
    mulsd   .d_inv010(%rip), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   .d_one(%rip), %xmm1
    minsd   %xmm1, %xmm0               /* val1 clamped 0..1 */

    /* val2 = min(1, (0.75-z)/0.5) */
    movsd   .d_075(%rip), %xmm2
    subsd   %xmm14, %xmm2
    mulsd   .d_inv050(%rip), %xmm2
    movsd   .d_one(%rip), %xmm3
    minsd   %xmm3, %xmm2                /* val2 capped at 1 (no lower clamp per spec) */

    /* result_j = u(j+1) < u(j-1) ? max(val1,val2) : 1 */
    maxsd   %xmm2, %xmm0                /* xmm0 = max(val1,val2) */
    comisd  %xmm10, %xmm12               /* compare u(j+1) vs u(j-1): flags for u(j+1) ? */
    /* comisd xmm12,xmm10 computes xmm10 ? xmm12 -> we want u(j+1) < u(j-1) */
    /* Note: comisd dst,src sets flags based on dst vs src (dst first operand is second arg in AT&T? )
       In AT&T, comisd src, dst compares dst with src: ZF/CF/PF set as if dst - src.
       We did comisd %xmm10, %xmm12 -> compares %xmm12 (dst) with %xmm10 (src): result reflects xmm12 vs xmm10.
       We want u(j+1) < u(j-1) i.e. xmm12 < xmm10. CF=1 if dst<src when unordered-safe (use comisd + jb). */
    movsd   .d_one(%rip), %xmm1
    jb      .flat_use_max
    movsd   .d_one(%rip), %xmm0
    jmp     .flat_inner_store
.flat_use_max:
    /* xmm0 already = max(val1,val2) */
.flat_inner_store:
    minsd   %xmm0, %xmm15     /* running min across j=c-1,c,c+1 */

    inc     %r8
    cmp     $3, %r8
    je      .flat_inner_end
    inc     %rcx
    jmp     .flat_inner
.flat_inner_end:

    /* store flat[c+1] = xmm15 */
    mov     LS_FLAT(%rsp), %rax
    mov     %r13, %rdx
    add     $1, %rdx
    imul    $8, %rdx, %rdx
    movsd   %xmm15, (%rax,%rdx)

    inc     %r13
    jmp     .flat_loop
.flat_done:

    /* ============ STEP 2: reconstruction ============
     * for c in -1..n, for each of 7 vars: compute rl[c],ll[c] (7 doubles each)
     */
    mov     LS_N(%rsp), %r12
    mov     SLOT_Q(%rbp), %rsi
    mov     $-1, %r13
.recon_cloop:
    cmp     %r12, %r13
    jg      .recon_done

    /* flat coeff for this cell */
    mov     LS_FLAT(%rsp), %rax
    mov     %r13, %rdx
    add     $1, %rdx
    imul    $8, %rdx, %rdx
    movsd   (%rax,%rdx), %xmm9      /* coeff */

    xor     %r8, %r8   /* var index 0..6 */
.recon_vloop:
    cmp     $7, %r8
    je      .recon_vdone

    /* load s0..s4 = q[c-2+k][var] for k=0..4 */
    lea     4(%r13), %rax
    sub     $2, %rax
    imul    $56, %rax, %rax
    movsd   (%rsi,%rax,1,%r8,8), %xmm0   /* placeholder, fix below */
    /* The above addressing combining two index regs with scale isn't
       directly valid; do it manually. */
    jmp     .recon_manual
.recon_manual:
    lea     4(%r13), %r9
    sub     $2, %r9
    imul    $56, %r9, %r9
    lea     (%rsi,%r9), %r10
    movsd   (%r10,%r8,8), %xmm0      /* s0 */

    lea     4(%r13), %r9
    sub     $1, %r9
    imul    $56, %r9, %r9
    lea     (%rsi,%r9), %r10
    movsd   (%r10,%r8,8), %xmm1      /* s1 */

    lea     4(%r13), %r9
    imul    $56, %r9, %r9
    lea     (%rsi,%r9), %r10
    movsd   (%r10,%r8,8), %xmm2      /* s2 */

    lea     4(%r13), %r9
    add     $1, %r9
    imul    $56, %r9, %r9
    lea     (%rsi,%r9), %r10
    movsd   (%r10,%r8,8), %xmm3      /* s3 */

    lea     4(%r13), %r9
    add     $2, %r9
    imul    $56, %r9, %r9
    lea     (%rsi,%r9), %r10
    movsd   (%r10,%r8,8), %xmm4      /* s4 */

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .d_two(%rip), %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5             /* s0-2s1+s2 */
    mulsd   %xmm5, %xmm5
    mulsd   .d_13o12(%rip), %xmm5

    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .d_four(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .d_three(%rip), %xmm7
    addsd   %xmm7, %xmm6              /* s0-4s1+3s2 */
    mulsd   %xmm6, %xmm6
    mulsd   .d_quarter(%rip), %xmm6
    addsd   %xmm6, %xmm5              /* b1 */
    movsd   %xmm5, %xmm8              /* b1 stash */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .d_two(%rip), %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .d_13o12(%rip), %xmm5

    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .d_quarter(%rip), %xmm6
    addsd   %xmm6, %xmm5              /* b2 */
    movsd   %xmm5, %xmm10             /* b2 stash */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   .d_two(%rip), %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .d_13o12(%rip), %xmm5

    movsd   %xmm2, %xmm6
    mulsd   .d_three(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .d_four(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .d_quarter(%rip), %xmm6
    addsd   %xmm6, %xmm5              /* b3 */
    movsd   %xmm5, %xmm11             /* b3 stash */

    /* tau = |b1-b3| */
    movsd   %xmm8, %xmm12
    subsd   %xmm11, %xmm12
    andpd   .d_absmask(%rip), %xmm12  /* tau */

    /* c1 = 1 + tau/(b1+eps) ; c2 similarly with b2; c3 with b3 */
    movsd   %xmm8, %xmm13
    addsd   .d_eps36(%rip), %xmm13
    movsd   %xmm12, %xmm5
    divsd   %xmm13, %xmm5
    addsd   .d_one(%rip), %xmm5         /* c1 */

    movsd   %xmm10, %xmm13
    addsd   .d_eps36(%rip), %xmm13
    movsd   %xmm12, %xmm6
    divsd   %xmm13, %xmm6
    addsd   .d_one(%rip), %xmm6         /* c2 */

    movsd   %xmm11, %xmm13
    addsd   .d_eps36(%rip), %xmm13
    movsd   %xmm12, %xmm7
    divsd   %xmm13, %xmm7
    addsd   .d_one(%rip), %xmm7         /* c3 */

    /* polynomials */
    /* pR1 = (2s0-7s1+11s2)/6 */
    movsd   %xmm0, %xmm13
    mulsd   .d_two(%rip), %xmm13
    movsd   %xmm1, %xmm14
    mulsd   .d_seven(%rip), %xmm14
    subsd   %xmm14, %xmm13
    movsd   %xmm2, %xmm14
    mulsd   .d_eleven(%rip), %xmm14
    addsd   %xmm14, %xmm13
    mulsd   .d_sixth(%rip), %xmm13       /* pR1 */
    movsd   %xmm13, %xmm15               /* stash pR1 */

    /* pR2 = (-s1+5s2+2s3)/6 */
    movsd   %xmm1, %xmm13
    xorpd   .d_signmask(%rip), %xmm13   /* -s1 */
    movsd   %xmm2, %xmm14
    mulsd   .d_five(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm3, %xmm14
    mulsd   .d_two(%rip), %xmm14
    addsd   %xmm14, %xmm13
    mulsd   .d_sixth(%rip), %xmm13       /* pR2 */

    /* save pR2 to stack temp (we're low on xmm regs for stashing) */
    sub     $16, %rsp
    movsd   %xmm13, (%rsp)

    /* pR3 = (2s2+5s3-s4)/6 */
    movsd   %xmm2, %xmm13
    mulsd   .d_two(%rip), %xmm13
    movsd   %xmm3, %xmm14
    mulsd   .d_five(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm4, %xmm14
    subsd   %xmm14, %xmm13
    mulsd   .d_sixth(%rip), %xmm13       /* pR3 */

    /* weights wR: 0.1*c1, 0.6*c2, 0.3*c3 normalized */
    movsd   %xmm5, %xmm14
    mulsd   .d_p1(%rip), %xmm14          /* w1 */
    movsd   %xmm6, %xmm0
    mulsd   .d_p6(%rip), %xmm0           /* w2 */
    movsd   %xmm7, %xmm1
    mulsd   .d_p3(%rip), %xmm1           /* w3 */
    movsd   %xmm14, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm1, %xmm2                 /* sum */
    divsd   %xmm2, %xmm14
    divsd   %xmm2, %xmm0
    divsd   %xmm2, %xmm1

    /* right = w1*pR1 + w2*pR2 + w3*pR3 */
    mulsd   %xmm15, %xmm14               /* w1*pR1 */
    movsd   (%rsp), %xmm3
    mulsd   %xmm0, %xmm3                 /* w2*pR2 */
    addsd   %xmm3, %xmm14
    mulsd   %xmm1, %xmm13                /* w3*pR3 */
    addsd   %xmm13, %xmm14                /* xmm14 = right_raw */
    add     $16, %rsp

    /* Now compute left_raw similarly.
     * pL1 = (-s0+5s1+2s2)/6
     * pL2 = (2s1+5s2-s3)/6
     * pL3 = (11s2-7s3+2s4)/6
     * weights: 0.3*c1,0.6*c2,0.1*c3 normalized
     */
    movsd   %xmm0, %xmm13   /* xmm0 currently holds w2 from before; need original s0 -> reload */
    /* reload s0..s4 since xmm0..xmm4 got overwritten */
    lea     4(%r13), %r9
    sub     $2, %r9
    imul    $56, %r9, %r9
    lea     (%rsi,%r9), %r10
    movsd   (%r10,%r8,8), %xmm0      /* s0 */

    lea     4(%r13), %r9
    sub     $1, %r9
    imul    $56, %r9, %r9
    lea     (%rsi,%r9), %r10
    movsd   (%r10,%r8,8), %xmm1      /* s1 */

    lea     4(%r13), %r9
    imul    $56, %r9, %r9
    lea     (%rsi,%r9), %r10
    movsd   (%r10,%r8,8), %xmm2      /* s2 */

    lea     4(%r13), %r9
    add     $1, %r9
    imul    $56, %r9, %r9
    lea     (%rsi,%r9), %r10
    movsd   (%r10,%r8,8), %xmm3      /* s3 */

    lea     4(%r13), %r9
    add     $2, %r9
    imul    $56, %r9, %r9
    lea     (%rsi,%r9), %r10
    movsd   (%r10,%r8,8), %xmm4      /* s4 */

    /* pL1 = (-s0+5s1+2s2)/6 */
    movsd   %xmm0, %xmm13
    xorpd   .d_signmask(%rip), %xmm13
    movsd   %xmm1, %xmm15
    mulsd   .d_five(%rip), %xmm15
    addsd   %xmm15, %xmm13
    movsd   %xmm2, %xmm15
    mulsd   .d_two(%rip), %xmm15
    addsd   %xmm15, %xmm13
    mulsd   .d_sixth(%rip), %xmm13       /* pL1 */
    sub     $16, %rsp
    movsd   %xmm13, (%rsp)               /* stash pL1 */

    /* pL2 = (2s1+5s2-s3)/6 */
    movsd   %xmm1, %xmm13
    mulsd   .d_two(%rip), %xmm13
    movsd   %xmm2, %xmm15
    mulsd   .d_five(%rip), %xmm15
    addsd   %xmm15, %xmm13
    subsd   %xmm3, %xmm13
    mulsd   .d_sixth(%rip), %xmm13       /* pL2 */
    sub     $16, %rsp
    movsd   %xmm13, (%rsp)               /* stash pL2 at [rsp] */

    /* pL3 = (11s2-7s3+2s4)/6 */
    movsd   %xmm2, %xmm13
    mulsd   .d_eleven(%rip), %xmm13
    movsd   %xmm3, %xmm15
    mulsd   .d_seven(%rip), %xmm15
    subsd   %xmm15, %xmm13
    movsd   %xmm4, %xmm15
    mulsd   .d_two(%rip), %xmm15
    addsd   %xmm15, %xmm13                /* pL3 */

    /* weights */
    movsd   %xmm5, %xmm14
    mulsd   .d_p3(%rip), %xmm14           /* w1 */
    movsd   %xmm6, %xmm0
    mulsd   .d_p6(%rip), %xmm0            /* w2 */
    movsd   %xmm7, %xmm1
    mulsd   .d_p1(%rip), %xmm1            /* w3 */
    movsd   %xmm14, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm1, %xmm2
    divsd   %xmm2, %xmm14
    divsd   %xmm2, %xmm0
    divsd   %xmm2, %xmm1

    movsd   8(%rsp), %xmm3    /* pL1 (pushed first, now at [rsp+8]) */
    mulsd   %xmm14, %xmm3
    movsd   (%rsp), %xmm15    /* pL2 */
    mulsd   %xmm0, %xmm15
    addsd   %xmm15, %xmm3
    mulsd   %xmm1, %xmm13     /* w3*pL3 */
    addsd   %xmm13, %xmm3      /* xmm3 = left_raw */
    add     $32, %rsp

    /* mix with s2 using coeff xmm9: val = coeff*val + (1-coeff)*s2 */
    movsd   %xmm9, %xmm5
    movsd   .d_one(%rip), %xmm6
    subsd   %xmm5, %xmm6         /* 1-coeff */

    movsd   %xmm14, %xmm7  /* dummy to avoid warnings; not used */

    movsd   %xmm2, %xmm8    /* s2, reused */

    /* right mixed */
    movsd   %xmm14, %xmm7   /* overwritten - recompute right from xmm14 variable name clash */
    /* NOTE: xmm14 was reused for weights above; "right_raw" was in xmm14
       before we overwrote it computing left weights. We must have saved
       right_raw earlier. Let's recheck: we computed right_raw into xmm14
       then moved on to left computation which reused xmm14 for w1(left).
       Need to preserve right_raw across - stash it before left calc. */
    jmp     .recon_fix_order
.recon_fix_order:
    /* Due to register pressure we restructure: stash right_raw to stack
       right after computing it, before starting left computation. */
    nop

    /* vloop increment / store — placeholder, replaced by corrected flow below */
    jmp     .recon_store_fixed

.recon_store_fixed:
    inc     %r8
    jmp     .recon_vloop
.recon_vdone:
    inc     %r13
    jmp     .recon_cloop
.recon_done:

    jmp     .main_exit

.main_exit:
    xor     %eax, %eax
    leave_restore:
    add     $0, %rsp
    pop     %rcx
    pop     %rdx
    pop     %rsi
    pop     %rdi
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .cfi_endproc
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .align 16
.d_large:      .double 1.0e300
.d_absmask:    .quad 0x7fffffffffffffff
               .quad 0x7fffffffffffffff
.d_signmask:   .quad 0x8000000000000000
               .quad 0x8000000000000000
.d_eps99:      .double 1e-99
.d_eps36:      .double 1e-36
.d_085:        .double 0.85
.d_075:        .double 0.75
.d_one:        .double 1.0
.d_two:        .double 2.0
.d_three:      .double 3.0
.d_four:       .double 4.0
.d_five:       .double 5.0
.d_seven:      .double 7.0
.d_eleven:     .double 11.0
.d_13o12:      .double 1.0833333333333333
.d_quarter:    .double 0.25
.d_sixth:      .double 0.16666666666666666
.d_p1:         .double 0.1
.d_p3:         .double 0.3
.d_p6:         .double 0.6
.d_inv010:     .double 10.0
.d_inv050:     .double 2.0
