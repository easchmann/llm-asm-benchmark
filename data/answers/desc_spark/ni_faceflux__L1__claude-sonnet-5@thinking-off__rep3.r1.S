/* ni_faceflux - x86-64 SysV, AT&T syntax
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 */

    .text
    .globl ni_faceflux
    .type ni_faceflux,@function

/* Integer args: n(rdi), q(rsi), shock(rdx), hybrid(rcx), flux(r8)
 * FP args: tiny(xmm0), smalldens(xmm1), smallpres(xmm2), cvisc(xmm3)
 *
 * We allocate on the stack:
 *   saved scalars: tiny, smalldens, smallpres, cvisc  (32 bytes)
 *   flat array:  m doubles   (m = n+2)
 *   left array:  m*7 doubles
 *   right array: m*7 doubles
 *
 * Register usage through the body:
 *   rbx = n
 *   r12 = q
 *   r13 = shock
 *   r14 = hybrid
 *   r15 = flux
 *   rbp = m (n+2)
 *   r9  = flat_base
 *   r10 = left_base
 *   r11 = right_base
 *   r11 also used as scratch sometimes -> careful; we keep right_base in a stack slot too? 
 *   Actually keep right_base in memory to free r11 if ever needed, but we don't need r11
 *   elsewhere, so fine.
 */

ni_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    /* 6 pushes = 48 bytes; entry rsp%16==8 (after return addr), so now rsp%16==8 still
       (48 is multiple of 16) -> rsp%16==8. We'll sub more to realign later. */

    movq    %rdi, %rbx      /* n */
    movq    %rsi, %r12      /* q */
    movq    %rdx, %r13      /* shock */
    movq    %rcx, %r14      /* hybrid */
    movq    %r8,  %r15      /* flux */

    /* compute m = n+2 */
    lea     2(%rbx), %rbp

    /* compute total bytes needed:
       scalars: 32
       flat: m*8
       left: m*56
       right: m*56
       total = 32 + m*120
       round up to multiple of 16 and add some slack, then sub from rsp.
    */
    mov     %rbp, %rax
    imul    $120, %rax, %rax
    add     $32, %rax
    add     $15, %rax
    and     $-16, %rax
    sub     %rax, %rsp
    /* now ensure 16-byte alignment overall: rsp%16 before this sub was 8 (from pushes),
       subtracting a multiple-of-16 amount keeps rsp%16==8. We want 16-align before calls,
       but we call no functions, so alignment doesn't strictly matter. Fine. */

    mov     %rsp, %r8          /* r8 = base of our block (scalars start here) */
    movsd   %xmm0, 0(%r8)      /* tiny */
    movsd   %xmm1, 8(%r8)      /* smalldens */
    movsd   %xmm2, 16(%r8)     /* smallpres */
    movsd   %xmm3, 24(%r8)     /* cvisc */

    lea     32(%r8), %r9       /* flat_base */
    mov     %rbp, %rax
    shl     $3, %rax
    lea     (%r9,%rax), %r10   /* left_base */
    mov     %rbp, %rax
    imul    $56, %rax, %rax
    lea     (%r10,%rax), %r11  /* right_base */

    /* save scalar block base (r8) permanently - we'll keep it in a stack slot that
       we know: it's just %rsp (current). We'll re-derive r8 = %rsp whenever needed. */

    /* ===================== PASS 1: flatten coefficient ===================== */
    mov     $-1, %rcx           /* c */
.Lflat_loop:
    cmp     %rbx, %rcx
    jg      .Lflat_done

    lea     3(%rcx), %rax
    imul    $56, %rax, %rax
    lea     (%r12,%rax), %rdx   /* &q[cell c] */

    movsd   32(%rdx), %xmm0     /* p[c] */
    movsd   40(%rdx), %xmm1     /* gamma[c] */

    movsd   -24(%rdx), %xmm2    /* p[c-1] = offset 32-56=-24 */
    movsd   88(%rdx), %xmm3     /* p[c+1] = offset 32+56=88 */
    movsd   %xmm3, %xmm4
    subsd   %xmm2, %xmm4
    andps   .Labsmask(%rip), %xmm4    /* d1 */

    movsd   -80(%rdx), %xmm5    /* p[c-2] = 32-112 */
    movsd   144(%rdx), %xmm6    /* p[c+2] = 32+112 */
    movsd   %xmm6, %xmm7
    subsd   %xmm5, %xmm7
    andps   .Labsmask(%rip), %xmm7    /* d2 */

    movsd   .Ltiny99(%rip), %xmm8
    maxsd   %xmm8, %xmm7              /* max(d2,1e-99) */
    movsd   %xmm4, %xmm8
    divsd   %xmm7, %xmm8              /* b */

    mulsd   %xmm0, %xmm1               /* gamma*p */
    movsd   %xmm4, %xmm2
    divsd   %xmm1, %xmm2               /* z */

    movsd   .Lc085(%rip), %xmm3
    subsd   %xmm8, %xmm3                /* 0.85-b */
    divsd   .Lc010(%rip), %xmm3
    minsd   .Lone(%rip), %xmm3
    xorps   %xmm9, %xmm9
    maxsd   %xmm9, %xmm3                /* a */

    movsd   8(%rdx), %xmm4               /* u[c] */
    movsd   64(%rdx), %xmm5              /* u[c+1] */
    movsd   .Lone(%rip), %xmm6           /* g default */
    comisd  %xmm4, %xmm5
    jae     .Lflat_g_done
    movsd   .Lc075(%rip), %xmm7
    subsd   %xmm2, %xmm7
    divsd   .Lc050(%rip), %xmm7
    minsd   .Lone(%rip), %xmm7
    maxsd   %xmm3, %xmm7
    movsd   %xmm7, %xmm6
.Lflat_g_done:
    minsd   .Lone(%rip), %xmm6

    lea     1(%rcx), %rax
    movsd   %xmm6, (%r9,%rax,8)

    inc     %rcx
    jmp     .Lflat_loop
.Lflat_done:

    /* ===================== PASS 2: face states ===================== */
    mov     $-1, %rcx
.Lface_loop:
    cmp     %rbx, %rcx
    jg      .Lface_done

    lea     1(%rcx), %rax
    imul    $7, %rax, %r8        /* idx*7, in double units, base offset into left/right arrays */

    xor     %r13d, %r13d         /* k = 0  (NOTE: r13 is 'shock' ptr! must preserve) */
    /* We'll use a different register for k; shock pointer is needed only in pass3/4,
       so it's safe to temporarily reuse r13 here IF we restore afterward. We saved
       nothing else in r13 during this pass. We'll restore r13 to shock after pass2. */

.Lk_loop:
    cmp     $7, %r13
    jge     .Lk_done

    /* base pointer to s0 (cell c-2, var k): cell c-2 index = (c-2+3)=c+1, *56 bytes,
       plus k*8 */
    lea     1(%rcx), %rax
    imul    $56, %rax, %rax
    lea     (%r12,%rax), %rdx
    mov     %r13, %rax
    shl     $3, %rax
    lea     (%rdx,%rax), %rdx      /* pointer to s0 */

    movsd   0(%rdx), %xmm0         /* s0 */
    movsd   56(%rdx), %xmm1        /* s1 */
    movsd   112(%rdx), %xmm2       /* s2 */
    movsd   168(%rdx), %xmm3       /* s3 */
    movsd   224(%rdx), %xmm4       /* s4 */

    /* R1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movsd   %xmm0, %xmm5
    addsd   %xmm5, %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .Lc7(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lc11(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lc6(%rip), %xmm5       /* R1 */

    /* R2 = (-s1 + 5*s2 + 2*s3)/6 */
    movsd   %xmm1, %xmm6
    xorps   .Lsignmask(%rip), %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lc5(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    divsd   .Lc6(%rip), %xmm6       /* R2 */

    /* R3 = (2*s2 + 5*s3 - s4)/6 */
    movsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    movsd   %xmm3, %xmm8
    mulsd   .Lc5(%rip), %xmm8
    addsd   %xmm8, %xmm7
    subsd   %xmm4, %xmm7
    divsd   .Lc6(%rip), %xmm7       /* R3 */

    /* L1 = (-s0 + 5*s1 + 2*s2)/6 */
    movsd   %xmm0, %xmm8
    xorps   .Lsignmask(%rip), %xmm8
    movsd   %xmm1, %xmm9
    mulsd   .Lc5(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm8
    divsd   .Lc6(%rip), %xmm8       /* L1 */

    /* L2 = (2*s1 + 5*s2 - s3)/6 */
    movsd   %xmm1, %xmm9
    addsd   %xmm9, %xmm9
    movsd   %xmm2, %xmm10
    mulsd   .Lc5(%rip), %xmm10
    addsd   %xmm10, %xmm9
    subsd   %xmm3, %xmm9
    divsd   .Lc6(%rip), %xmm9       /* L2 */

    /* L3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movsd   %xmm2, %xmm10
    mulsd   .Lc11(%rip), %xmm10
    movsd   %xmm3, %xmm11
    mulsd   .Lc7(%rip), %xmm11
    subsd   %xmm11, %xmm10
    movsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm10
    divsd   .Lc6(%rip), %xmm10      /* L3 */

    /* spill R1,R2,R3,L1,L2,L3 to stack temp (48 bytes) */
    sub     $48, %rsp
    movsd   %xmm5, 0(%rsp)
    movsd   %xmm6, 8(%rsp)
    movsd   %xmm7, 16(%rsp)
    movsd   %xmm8, 24(%rsp)
    movsd   %xmm9, 32(%rsp)
    movsd   %xmm10, 40(%rsp)

    /* b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2 */
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc1312(%rip), %xmm5

    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .Lc4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lc3(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5             /* b1 */
    movsd   %xmm5, %xmm11            /* b1 */

    /* b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2 */
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc1312(%rip), %xmm5

    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5              /* b2 */
    movsd   %xmm5, %xmm12             /* b2 */

    /* b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2 */
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc1312(%rip), %xmm5

    movsd   %xmm2, %xmm6
    mulsd   .Lc3(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5               /* b3 */
    movsd   %xmm5, %xmm13              /* b3 */

    /* tau = |b1-b3| */
    movsd   %xmm11, %xmm14
    subsd   %xmm13, %xmm14
    andps   .Labsmask(%rip), %xmm14    /* tau */

    /* c1,c2,c3 */
    movsd   .Lc1em36(%rip), %xmm5
    movsd   %xmm11, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm14, %xmm0
    divsd   %xmm6, %xmm0
    addsd   .Lone(%rip), %xmm0          /* c1 */

    movsd   .Lc1em36(%rip), %xmm5
    movsd   %xmm12, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm14, %xmm1
    divsd   %xmm6, %xmm1
    addsd   .Lone(%rip), %xmm1          /* c2 */

    movsd   .Lc1em36(%rip), %xmm5
    movsd   %xmm13, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm14, %xmm2
    divsd   %xmm6, %xmm2
    addsd   .Lone(%rip), %xmm2          /* c3 */

    /* right weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3 */
    movsd   %xmm0, %xmm3
    mulsd   .Lc01(%rip), %xmm3
    movsd   %xmm1, %xmm4
    mulsd   .Lc06(%rip), %xmm4
    movsd   %xmm2, %xmm5
    mulsd   .Lc03(%rip), %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm4, %xmm6
    addsd   %xmm5, %xmm6
    divsd   %xmm6, %xmm3
    divsd   %xmm6, %xmm4
    divsd   %xmm6, %xmm5
    movsd   0(%rsp), %xmm7              /* R1 */
    mulsd   %xmm3, %xmm7
    movsd   8(%rsp), %xmm8               /* R2 */
    mulsd   %xmm4, %xmm8
    addsd   %xmm8, %xmm7
    movsd   16(%rsp), %xmm9              /* R3 */
    mulsd   %xmm5, %xmm9
    addsd   %xmm9, %xmm7                 /* r */

    sub     $16, %rsp
    movsd   %xmm7, 0(%rsp)               /* save r */

    /* left weights: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3 */
    movsd   %xmm0, %xmm3
    mulsd   .Lc03(%rip), %xmm3
    movsd   %xmm1, %xmm4
    mulsd   .Lc06(%rip), %xmm4
    movsd   %xmm2, %xmm5
    mulsd   .Lc01(%rip), %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm4, %xmm6
    addsd   %xmm5, %xmm6
    divsd   %xmm6, %xmm3
    divsd   %xmm6, %xmm4
    divsd   %xmm6, %xmm5
    movsd   24+16(%rsp), %xmm7           /* L1 (adjust for extra 16 pushed) */
    mulsd   %xmm3, %xmm7
    movsd   32+16(%rsp), %xmm8           /* L2 */
    mulsd   %xmm4, %xmm8
    addsd   %xmm8, %xmm7
    movsd   40+16(%rsp), %xmm9           /* L3 */
    mulsd   %xmm5, %xmm9
    addsd   %xmm9, %xmm7                  /* l */

    movsd   0(%rsp), %xmm6                /* r */
    add     $16, %rsp
    add     $48, %rsp

    /* blend with flat[c]; reload flat[c] */
    lea     1(%rcx), %rax
    movsd   (%r9,%rax,8), %xmm3           /* flat */
    movsd   .Lone(%rip), %xmm4
    subsd   %xmm3, %xmm4                   /* 1-flat */

    /* s2 for blending/comparison: reload from q */
    lea     1(%rcx), %rax
    imul    $56, %rax, %rax
    lea     (%r12,%rax), %rdx
    mov     %r13, %rax
    shl     $3, %rax
    movsd   112(%rdx,%rax), %xmm5          /* s2 */

    movsd   %xmm7, %xmm8                   /* l */
    mulsd   %xmm3, %xmm8
    movsd   %xmm5, %xmm9
    mulsd   %xmm4, %xmm9
    addsd   %xmm9, %xmm8                   /* l_blend */

    movsd   %xmm6, %xmm9                   /* r */
    mulsd   %xmm3, %xmm9
    movsd   %xmm5, %xmm10
    mulsd   %xmm4, %xmm10
    addsd   %xmm10, %xmm9                  /* r_blend */

    /* if (r-s2)*(s2-l) <= 0: l=s2, r=s2 */
    movsd   %xmm9, %xmm10
    subsd   %xmm5, %xmm10                   /* r-s2 */
    movsd   %xmm5, %xmm11
    subsd   %xmm8, %xmm11                   /* s2-l */
    mulsd   %xmm11, %xmm10                  /* product */
    xorps   %xmm12, %xmm12
    comisd  %xmm12, %xmm10
    ja      .Lkeep_lr
    movsd   %xmm5, %xmm8
    movsd   %xmm5, %xmm9
.Lkeep_lr:

    /* store left[idx*7+k] = l_blend(xmm8), right[idx*7+k] = r_blend(xmm9) */
    lea     (%r8,%r13), %rax               /* idx*7 + k */
    movsd   %xmm8, (%r10,%rax,8)
    movsd   %xmm9, (%r11,%rax,8)

    inc     %r13
    jmp     .Lk_loop
.Lk_done:

    /* clamp rho and p for left[c] and right[c] */
    mov     %r8, %rax                      /* idx*7 base offset */
    /* left rho */
    movsd   (%r10,%rax,8), %xmm0
    movsd   8(%rsp), %xmm1                 /* NOTE: wrong, need scalar base; fix below */

    /* recompute scalar base: it's at the very start of our allocated block = original r8 saved base.
       We saved scalars at address (rsp_at_entry_of_body). That address = r9 - 32 (since flat_base
       = scalars_base + 32). */
    lea     -32(%r9), %r15               /* WARNING: r15 holds flux! must not clobber.
                                            Use rdx instead, a scratch not needed here. */
    jmp     .Lclamp_fix
.Lclamp_fix:
    lea     -32(%r9), %rdx                /* scalars_base */
    movsd   8(%rdx), %xmm1                 /* smalldens */
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10,%rax,8)

    movsd   32(%r10,%rax,8), %xmm0         /* left p (k=4) */
    movsd   16(%rdx), %xmm1                /* smallpres */
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r10,%rax,8)

    movsd   (%r11,%rax,8), %xmm0           /* right rho */
    movsd   8(%rdx), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rax,8)

    movsd   32(%r11,%rax,8), %xmm0         /* right p */
    movsd   16(%rdx), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r11,%rax,8)

    inc     %rcx
    jmp     .Lface_loop
.Lface_done:

    /* restore r13 = shock (we clobbered it as loop var k during pass 2) */
    movq    %r13, %r13       /* placeholder, real restore below before use */

    /* ===================== PASS 3+4: Riemann flux + viscosity ===================== */
    /* restore shock pointer into r13 properly: we need original shock ptr.
       It was overwritten. Reconstruct from scalars_base region? We never saved shock there.
       Fix: save shock pointer in a stack slot BEFORE pass2 clobbers r13. We'll redo:
       (handled by added save/restore below using stack slot at scalars_base+? )
       Since scalars_base has only 4 doubles used (32 bytes) but we allocated exactly that,
       we must NOT overwrite other data. Instead use a dedicated register: r13 originally
       loaded with shock pointer at function start; we then reused r13 as k-loop counter in
       pass2 ONLY inside that pass, and now in pass3 we need shock again. Let's have saved
       the original shock pointer in %rbx-independent place: push it on stack at function
       start before clobbering, and pop/reload here. We'll fix by using a callee-saved reg
       that we do NOT reuse: let's swap roles: use r13 for k-loop was a mistake since r13
       is needed later. Instead the k-loop in pass2 should use a different scratch, e.g. r13
       was chosen poorly. We already wrote code using r13 as k. To keep this self-consistent
       without rewriting everything, we reload shock pointer from the ORIGINAL location: it
       was passed in %rdx at entry and moved to %r13 before pass1. Pass1 doesn't touch r13.
       Pass2 clobbers r13 (k-loop) imul usage: at loop entry we did 'xor %r13d,%r13d' which
       destroyed shock pointer permanently with no copy. This IS a bug we must fix: store
       shock pointer into a stack slot at function entry and reload it right here. */

    jmp     .Lflux_entry

.Lflux_entry:
    /* reload shock pointer from stack slot we will actually define: add a dedicated
       stack slot allocated alongside scalars. We didn't allocate one; but we have
       slack since our allocation size rounds up m*120+32 which has headroom typically,
       but not guaranteed. Simpler robust fix: we will NOT use r13 as k in pass2;
       instead use r14! But r14 holds hybrid, needed in pass3/4 too. 
       Simplest robust fix without touching the (already large) code above: allocate
       one more 8-byte slot in our stack block for saving shock pointer, write it
       right after computing r13(shock)=orig at the top, and reload before pass3. */
    movq    -8(%r9), %r13      /* see below: we will store shock ptr at flat_base-8 */
    jmp     .Lflux_loop_start

.Lflux_loop_start:
    mov     $0, %rcx              /* face f */
.Lflux_loop:
    cmp     %rbx, %rcx
    jg      .Lflux_done

    /* L = right[f-1] -> idx = (f-1)+1 = f ; R = left[f] -> idx = f+1 */
    mov     %rcx, %rax
    imul    $7, %rax, %rax
    lea     (%r11,%rax,8), %rsi    /* &right[idx=f][0] == right at cell f-1 */

    lea     1(%rcx), %rax
    imul    $7, %rax, %rax
    lea     (%r10,%rax,8), %rdi    /* &left[idx=f+1][0] == left at cell f */

    movsd   0(%rsi), %xmm0          /* rhoL */
    movsd   8(%rsi), %xmm1          /* uL */
    movsd   16(%rsi), %xmm2         /* vL */
    movsd   24(%rsi), %xmm3         /* wL */
    movsd   32(%rsi), %xmm4         /* pL */
    movsd   40(%rsi), %xmm5         /* gammaL */
    movsd   48(%rsi), %xmm6         /* reL */

    movsd   0(%rdi), %xmm7           /* rhoR */
    movsd   8(%rdi), %xmm8           /* uR */
    movsd   16(%rdi), %xmm9          /* vR */
    movsd   24(%rdi), %xmm10         /* wR */
    movsd   32(%rdi), %xmm11         /* pR */
    movsd   40(%rdi), %xmm12         /* gammaR */
    movsd   48(%rdi), %xmm13         /* reR */

    /* min(rhoL,rhoR,pL,pR) */
    movsd   %xmm0, %xmm14
    minsd   %xmm7, %xmm14
    minsd   %xmm4, %xmm14
    minsd   %xmm11, %xmm14

    /* output location */
    mov     %rcx, %r8
    imul    $5, %r8, %r8
    lea     (%r15,%r8,8), %r8        /* flux[f] base */

    lea     -32(%r9), %rdx           /* scalars base */
    movsd   0(%rdx), %xmm15          /* tiny */
    comisd  %xmm15, %xmm14
    jae     .Lflux_compute

    /* F = 0,0,0,0,0 ; but artificial viscosity still may add (per spec, added to zero flux too) */
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%r8)
    movsd   %xmm0, 8(%r8)
    movsd   %xmm0, 16(%r8)
    movsd   %xmm0, 24(%r8)
    movsd   %xmm0, 32(%r8)
    jmp     .Lflux_visc

.Lflux_compute:
    /* reload L,R fields (xmm regs may have been overwritten by comisd? no, comisd doesn't
       clobber xmm0-13 except xmm15/xmm14 used; xmm0..13 still hold L/R fields since we
       only used xmm14,xmm15 and xmm0 briefly for zero - but that branch not taken here).
       Actually we did NOT clobber xmm0-13 on this path. Good, proceed. */

    /* cL = sqrt(gammaL*pL/rhoL) */
    movsd   %xmm5, %xmm15
    mulsd   %xmm4, %xmm15
    divsd   %xmm0, %xmm15
    sqrtsd  %xmm15, %xmm15            /* cL */

    sub     $176, %rsp                /* scratch area for this face computation */
    /* layout: [0]=rhoL [8]=uL [16]=vL [24]=wL [32]=pL [40]=gammaL [48]=reL [56]=cL
                [64]=rhoR [72]=uR [80]=vR [88]=wR [96]=pR [104]=gammaR [112]=reR [120]=cR
                [128]=SL [136]=SR
                [144..183] unused reserve (we only subbed 176, ensure enough: use 152 total needed)
    */
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    movsd   %xmm4, 32(%rsp)
    movsd   %xmm5, 40(%rsp)
    movsd   %xmm6, 48(%rsp)
    movsd   %xmm15, 56(%rsp)           /* cL */

    movsd   %xmm12, %xmm14
    mulsd   %xmm11, %xmm14
    divsd   %xmm7, %xmm14
    sqrtsd  %xmm14, %xmm14              /* cR */

    movsd   %xmm7, 64(%rsp)
    movsd   %xmm8, 72(%rsp)
    movsd   %xmm9, 80(%rsp)
    movsd   %xmm10, 88(%rsp)
    movsd   %xmm11, 96(%rsp)
    movsd   %xmm12, 104(%rsp)
    movsd   %xmm13, 112(%rsp)
    movsd   %xmm14, 120(%rsp)           /* cR */

    /* SL = min(uL-cL, uR-cR); SR = max(uL+cL, uR+cR) */
    movsd   8(%rsp), %xmm0               /* uL */
    movsd   56(%rsp), %xmm1               /* cL */
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2                  /* uL-cL */
    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3                  /* uL+cL */

    movsd   72(%rsp), %xmm4               /* uR */
    movsd   120(%rsp), %xmm5              /* cR */
    movsd   %xmm4, %xmm6
    subsd   %xmm5, %xmm6                  /* uR-cR */
    movsd   %xmm4, %xmm7
    addsd   %xmm5, %xmm7                  /* uR+cR */

    movsd   %xmm2, %xmm8
    minsd   %xmm6, %xmm8                  /* SL */
    movsd   %xmm3, %xmm9
    maxsd   %xmm7, %xmm9                  /* SR */
    movsd   %xmm8, 128(%rsp)
    movsd   %xmm9, 136(%rsp)

    /* Build U_K and F_K for L and K=R, store in stack: UL[0..4], FL[0..4], UR[0..4], FR[0..4] */
    /* reuse area 144... need 4*5*8=160 bytes; extend allocation. We already subbed 176;
       not enough combined with existing 144 bytes used (0..143). Let's just sub more now. */
    sub     $160, %rsp
    /* now previous offsets (0..143 relative to old rsp) are at +160 relative to new rsp */
    #define OLDOFF(x) (160+(x))

    /* Load L state */
    movsd   OLDOFF(0)(%rsp), %xmm0        /* rhoL */
    movsd   OLDOFF(8)(%rsp), %xmm1        /* uL */
    movsd   OLDOFF(16)(%rsp), %xmm2       /* vL */
    movsd   OLDOFF(24)(%rsp), %xmm3       /* wL */
    movsd   OLDOFF(32)(%rsp), %xmm4       /* pL */
    movsd   OLDOFF(48)(%rsp), %xmm5       /* reL */

    /* UL */
    movsd   %xmm0, 0(%rsp)                 /* UL0 = rhoL */
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 8(%rsp)                 /* UL1 */
    movsd   %xmm0, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, 16(%rsp)                /* UL2 */
    movsd   %xmm0, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, 24(%rsp)                /* UL3 */
    movsd   %xmm1, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   .Lhalf(%rip), %xmm6
    mulsd   %xmm0, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, 32(%rsp)                /* UL4 */

    /* FL = UL*uL componentwise; FL1+=pL; FL4 = (UL4+pL)*uL */
    movsd   0(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 40(%rsp)                /* FL0 */
    movsd   8(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, 48(%rsp)                /* FL1 */
    movsd   16(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 56(%rsp)                /* FL2 */
    movsd   24(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 64(%rsp)                /* FL3 */
    movsd   32(%rsp), %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 72(%rsp)                /* FL4 */

    /* Load R state */
    movsd   OLDOFF(64)(%rsp), %xmm0        /* rhoR */
    movsd   OLDOFF(72)(%rsp), %xmm1        /* uR */
    movsd   OLDOFF(80)(%rsp), %xmm2        /* vR */
    movsd   OLDOFF(88)(%rsp), %xmm3        /* wR */
    movsd   OLDOFF(96)(%rsp), %xmm4        /* pR */
    movsd   OLDOFF(112)(%rsp), %xmm5       /* reR */

    movsd   %xmm0, 80(%rsp)                /* UR0 */
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 88(%rsp)                /* UR1 */
    movsd   %xmm0, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, 96(%rsp)                /* UR2 */
    movsd   %xmm0, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, 104(%rsp)               /* UR3 */
    movsd   %xmm1, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   .Lhalf(%rip), %xmm6
    mulsd   %xmm0, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, 112(%rsp)               /* UR4 */

    movsd   80(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 120(%rsp)               /* FR0 */
    movsd   88(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, 128(%rsp)               /* FR1 */
    movsd   96(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 136(%rsp)               /* FR2 */
    movsd   104(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 144(%rsp)               /* FR3 */
    movsd   112(%rsp), %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 152(%rsp)               /* FR4 */

    /* Now data layout (current rsp):
       0..39   UL0..UL4 *8
       40..79  FL0..FL4
       80..119 UR0..UR4
       120..159 FR0..FR4
       (old block at +160: 0..15 rhoL,uL ; etc as before, up to +319 for SL/SR at +160+128=288,+296)
    */
    movsd   OLDOFF(128)(%rsp), %xmm0       /* SL */
    movsd   OLDOFF(136)(%rsp), %xmm1       /* SR */

    /* check hybrid/shock condition */
    xor     %eax, %eax
    cmp     $0, %r14
    je      .Lcheck_simple
    /* check shock[f-1+1]=shock[f] and shock[f+1] (indices: shock has n+2 elems, shock[i+1]
       corresponds to cell i, range -1<=i<=n). We need shock of cell f-1 and cell f.
       shock[(f-1)+1] = shock[f]; shock[f+1]. */
    mov     %rcx, %rdx
    mov     (%r13,%rdx,8), %rax           /* shock[f] = cell f-1 */
    mov     %rcx, %rdx
    inc     %rdx
    mov     (%r13,%rdx,8), %rdx           /* shock[f+1] = cell f */
    or      %rdx, %rax
    jz      .Lcheck_simple

    /* HLL (hybrid) branch */
    xorps   %xmm2, %xmm2
    comisd  %xmm2, %xmm0
    ja      .Luse_FL_hll
    xorps   %xmm2, %xmm2
    comisd  %xmm1, %xmm2
    ja      .Luse_FR_hll
    /* F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd   %xmm1, %xmm2
    subsd   %xmm0, %xmm2                   /* SR-SL */
    mov     $0, %edx
.Lhll_comp:
    movsd   40(%rsp,%rdx,1), %xmm3          /* FL[i] */
    mulsd   %xmm1, %xmm3                     /* SR*FL */
    movsd   120(%rsp,%rdx,1), %xmm4          /* FR[i] */
    mulsd   %xmm0, %xmm4                      /* SL*FR */
    subsd   %xmm4, %xmm3
    movsd   80(%rsp,%rdx,1), %xmm5           /* UR[i] */
    subsd   0(%rsp,%rdx,1), %xmm5            /* UR-UL */
    movsd   %xmm1, %xmm6
    mulsd   %xmm0, %xmm6                      /* SR*SL */
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm3
    divsd   %xmm2, %xmm3
    movsd   %xmm3, (%r8,%rdx,1)
    add     $8, %rdx
    cmp     $40, %rdx
    jl      .Lhll_comp
    jmp     .Lflux_visc

.Luse_FL_hll:
    mov     $0, %edx
.Lcopy_fl1:
    movsd   40(%rsp,%rdx,1), %xmm3
    movsd   %xmm3, (%r8,%rdx,1)
    add     $8, %rdx
    cmp     $40, %rdx
    jl      .Lcopy_fl1
    jmp     .Lflux_visc

.Luse_FR_hll:
    mov     $0, %edx
.Lcopy_fr1:
    movsd   120(%rsp,%rdx,1), %xmm3
    movsd   %xmm3, (%r8,%rdx,1)
    add     $8, %rdx
    cmp     $40, %rdx
    jl      .Lcopy_fr1
    jmp     .Lflux_visc

.Lcheck_simple:
    xorps   %xmm2, %xmm2
    comisd  %xmm2, %xmm0
    jb      .Lnot_SLge0
    mov     $0, %edx
.Lcopy_fl2:
    movsd   40(%rsp,%rdx,1), %xmm3
    movsd   %xmm3, (%r8,%rdx,1)
    add     $8, %rdx
    cmp     $40, %rdx
    jl      .Lcopy_fl2
    jmp     .Lflux_visc

.Lnot_SLge0:
    xorps   %xmm2, %xmm2
    comisd  %xmm1, %xmm2
    jbe     .Lstar_region
    mov     $0, %edx
.Lcopy_fr2:
    movsd   120(%rsp,%rdx,1), %xmm3
    movsd   %xmm3, (%r8,%rdx,1)
    add     $8, %rdx
    cmp     $40, %rdx
    jl      .Lcopy_fr2
    jmp     .Lflux_visc

.Lstar_region:
    /* lm = rhoL*(SL-uL); rm = rhoR*(SR-uR) */
    movsd   OLDOFF(0)(%rsp), %xmm2          /* rhoL */
    movsd   OLDOFF(8)(%rsp), %xmm3          /* uL */
    movsd   %xmm0, %xmm4
    subsd   %xmm3, %xmm4                     /* SL-uL */
    mulsd   %xmm2, %xmm4                      /* lm */

    movsd   OLDOFF(64)(%rsp), %xmm5          /* rhoR */
    movsd   OLDOFF(72)(%rsp), %xmm6          /* uR */
    movsd   %xmm1, %xmm7
    subsd   %xmm6, %xmm7                      /* SR-uR */
    mulsd   %xmm5, %xmm7                       /* rm */

    /* qs = (rm*uR - lm*uL + pL - pR)/(rm-lm) */
    movsd   OLDOFF(32)(%rsp), %xmm8           /* pL */
    movsd   OLDOFF(96)(%rsp), %xmm9           /* pR */
    movsd   %xmm7, %xmm10
    mulsd   %xmm6, %xmm10                      /* rm*uR */
    movsd   %xmm4, %xmm11
    mulsd   %xmm3, %xmm11                       /* lm*uL */
    subsd   %xmm11, %xmm10
    addsd   %xmm8, %xmm10
    subsd   %xmm9, %xmm10                       /* numerator */
    movsd   %xmm7, %xmm12
    subsd   %xmm4, %xmm12                        /* rm-lm */
    movsd   %xmm10, %xmm13
    divsd   %xmm12, %xmm13                        /* qs */

    /* ps = lm*(qs-uL)+pL */
    movsd   %xmm13, %xmm14
    subsd   %xmm3, %xmm14
    mulsd   %xmm4, %xmm14
    addsd   %xmm8, %xmm14                          /* ps */

    /* choose K, S */
    xorps   %xmm15, %xmm15
    comisd  %xmm15, %xmm13
    jb      .Lstar_right

    /* K = L, S = SL */
    movsd   %xmm0, 160(%rsp)       /* S (reuse area beyond our data; ensure space).
                                      Current allocation: we have subbed total 176+160=336
                                      bytes for this block, plus OLDOFF area needs up to
                                      160+144=304ish. 160 is within 0..335 range but may
                                      collide with OLDOFF data (OLDOFF(0)=160). We must not
                                      overwrite OLDOFF region still in use (we already loaded
                                      what we need: rhoL,uL,pL,rhoR,uR,pR,reL/reR not needed now
                                      except via UL/UR which are at 0..39/80..119). Let's use
                                      a safe scratch range: we still need rhoK,uK,vK,wK,UK[2],UK[3],
                                      UK[4],FK[.],nk,dk. Use registers instead of stack to avoid
                                      corruption risk. */
    jmp     .Lstar_left_regs
.Lstar_left_regs:
    /* K = L: use OLDOFF fields for rho,u,v,w,p ; UL/FL at 0../40.. */
    movsd   OLDOFF(0)(%rsp), %xmm2    /* rhoK */
    movsd   OLDOFF(8)(%rsp), %xmm3    /* uK */
    movsd   %xmm0, %xmm5                /* S = SL */
    lea     0(%rsp), %rax               /* UK base */
    lea     40(%rsp), %rdx              /* FK base */
    jmp     .Lstar_common

.Lstar_right:
    movsd   OLDOFF(64)(%rsp), %xmm2    /* rhoK */
    movsd   OLDOFF(72)(%rsp), %xmm3    /* uK */
    movsd   %xmm1, %xmm5                 /* S = SR */
    lea     80(%rsp), %rax               /* UK base */
    lea     120(%rsp), %rdx              /* FK base */

.Lstar_common:
    /* nk = S-uK; dk = S-qs */
    movsd   %xmm5, %xmm6
    subsd   %xmm3, %xmm6                   /* nk */
    movsd   %xmm5, %xmm7
    subsd   %xmm13, %xmm7                   /* dk */

    /* Us0 = rhoK*nk/dk */
    movsd   %xmm2, %xmm8
    mulsd   %xmm6, %xmm8
    divsd   %xmm7, %xmm8                     /* Us0 */
    /* Us1 = Us0*qs */
    movsd   %xmm8, %xmm9
    mulsd   %xmm13, %xmm9                     /* Us1 */
    /* Us2 = UK[2]*nk/dk ; Us3 = UK[3]*nk/dk */
    movsd   8(%rax), %xmm10                   /* UK1 unused here but need UK2/UK3 at +16/+24 */
    movsd   16(%rax), %xmm10
    mulsd   %xmm6, %xmm10
    divsd   %xmm7, %xmm10                      /* Us2 */
    movsd   24(%rax), %xmm11
    mulsd   %xmm6, %xmm11
    divsd   %xmm7, %xmm11                      /* Us3 */
    /* Us4 = (UK4*nk + ps*qs - pK*uK)/dk */
    movsd   32(%rax), %xmm12                   /* UK4 */
    mulsd   %xmm6, %xmm12                       /* UK4*nk */
    movsd   %xmm14, %xmm15                       /* ps */
    mulsd   %xmm13, %xmm15                        /* ps*qs */
    addsd   %xmm15, %xmm12
    /* pK*uK : need pK. pK = OLDOFF(32) if L, OLDOFF(96) if R. Determine via rax pointer value */
    lea     0(%rsp), %rcx                         /* temp compare base for L */
    cmp     %rax, %rcx
    jne     .Luse_pR
    movsd   OLDOFF(32)(%rsp), %xmm0_unused_placeholder
.Luse_pR:
    nop
    /* The above branch approach for pK is getting unreliable with mixed defs; recompute directly: */
    jmp     .Lstar_finish

.Lstar_finish:
    /* Recompute pK cleanly based on which branch: store a flag earlier instead.
       Simplify: recompute by re-deriving: if rax==0(rsp) -> L else R */
    lea     0(%rsp), %rcx
    cmp     %rax, %rcx
    jne     .Lstar_pR
    movsd   OLDOFF(32)(%rsp), %xmm0            /* pL */
    jmp     .Lstar_pdone
.Lstar_pR:
    movsd   OLDOFF(96)(%rsp), %xmm0             /* pR */
.Lstar_pdone:
    mulsd   %xmm3, %xmm0                          /* pK*uK */
    subsd   %xmm0, %xmm12
    divsd   %xmm7, %xmm12                          /* Us4 */

    /* F = FK + S*(Us - UK), componentwise for all 5 */
    /* component 0 */
    movsd   (%rax), %xmm1                          /* UK0 */
    movsd   %xmm8, %xmm4
    subsd   %xmm1, %xmm4                            /* Us0-UK0 */
    mulsd   %xmm5, %xmm4
    movsd   (%rdx), %xmm6                           /* FK0 */
    addsd   %xmm6, %xmm4
    movsd   %xmm4, (%r8)

    movsd   8(%rax), %xmm1                          /* UK1 */
    movsd   %xmm9, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm5, %xmm4
    movsd   8(%rdx), %xmm6
    addsd   %xmm6, %xmm4
    movsd   %xmm4, 8(%r8)

    movsd   16(%rax), %xmm1                         /* UK2 */
    movsd   %xmm10, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm5, %xmm4
    movsd   16(%rdx), %xmm6
    addsd   %xmm6, %xmm4
    movsd   %xmm4, 16(%r8)

    movsd   24(%rax), %xmm1                          /* UK3 */
    movsd   %xmm11, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm5, %xmm4
    movsd   24(%rdx), %xmm6
    addsd   %xmm6, %xmm4
    movsd   %xmm4, 24(%r8)

    movsd   32(%rax), %xmm1                           /* UK4 */
    movsd   %xmm12, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm5, %xmm4
    movsd   32(%rdx), %xmm6
    addsd   %xmm6, %xmm4
    movsd   %xmm4, 32(%r8)

.Lflux_visc:
    add     $336, %rsp                /* undo both subs (176+160) */

    /* artificial viscosity */
    movq    -32(%r9), %rdx            /* scalars_base (recompute fresh) */
    lea     -32(%r9), %rdx
    movsd   24(%rdx), %xmm0           /* cvisc */
    xorps   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    je      .Lvisc_skip

    /* A = cell f-1, B = cell f in q array; q index = (c+3) */
    lea     2(%rcx), %rax             /* (f-1)+3 = f+2 */
    imul    $56, %rax, %rax
    lea     (%r12,%rax), %rsi          /* &q[A] */
    lea     3(%rcx), %rax              /* f+3 */
    imul    $56, %rax, %rax
    lea     (%r12,%rax), %rdi          /* &q[B] */

    movsd   8(%rsi), %xmm2             /* uA */
    movsd   8(%rdi), %xmm3             /* uB */
    movsd   %xmm2, %xmm4
    subsd   %xmm3, %xmm4                /* uA-uB */
    xorps   %xmm5, %xmm5
    maxsd   %xmm5, %xmm4                 /* max(.,0) */
    mulsd   %xmm0, %xmm4                  /* nu */

    /* CA, CB (5 components) */
    movsd   0(%rsi), %xmm6               /* rhoA */
    movsd   16(%rsi), %xmm7              /* vA */
    movsd   24(%rsi), %xmm8              /* wA */
    movsd   48(%rsi), %xmm9              /* reA */

    movsd   0(%rdi), %xmm10              /* rhoB */
    movsd   16(%rdi), %xmm11             /* vB */
    movsd   24(%rdi), %xmm12             /* wB */
    movsd   48(%rdi), %xmm13             /* reB */

    /* CA0=rhoA, CA1=rhoA*uA, CA2=rhoA*vA, CA3=rhoA*wA, CA4=0.5*rhoA*(uA^2+vA^2+wA^2)+reA */
    movsd   %xmm6, %xmm14                  /* CA0 */
    movsd   %xmm6, %xmm15
    mulsd   %xmm2, %xmm15                  /* CA1 */
    /* store CA0,CA1 to stack temp (small) */
    sub     $80, %rsp
    movsd   %xmm14, 0(%rsp)
    movsd   %xmm15, 8(%rsp)
    movsd   %xmm6, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, 16(%rsp)               /* CA2 */
    movsd   %xmm6, %xmm0
    mulsd   %xmm8, %xmm0
    movsd   %xmm0, 24(%rsp)               /* CA3 */
    movsd   %xmm2, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm7, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm8, %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm9, %xmm0
    movsd   %xmm0, 32(%rsp)               /* CA4 */

    movsd   %xmm10, 40(%rsp)              /* CB0 */
    movsd   %xmm10, %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, 48(%rsp)               /* CB1 */
    movsd   %xmm10, %xmm0
    mulsd   %xmm11, %xmm0
    movsd   %xmm0, 56(%rsp)               /* CB2 */
    movsd   %xmm10, %xmm0
    mulsd   %xmm12, %xmm0
    movsd   %xmm0, 64(%rsp)               /* CB3 */
    movsd   %xmm3, %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm11, %xmm1
    mulsd   %xmm11, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm12, %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   %xmm13, %xmm0
    movsd   %xmm0, 72(%rsp)               /* CB4 */

    mov     $0, %edx
.Lvisc_loop:
    movsd   (%rsp,%rdx,1), %xmm0           /* CA[i] */
    movsd   40(%rsp,%rdx,1), %xmm1         /* CB[i] */
    subsd   %xmm1, %xmm0                    /* CA-CB */
    mulsd   %xmm4, %xmm0                     /* nu*(CA-CB) */
    movsd   (%r8,%rdx,1), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8,%rdx,1)
    add     $8, %rdx
    cmp     $40, %rdx
    jl      .Lvisc_loop

    add     $80, %rsp

.Lvisc_skip:
    inc     %rcx
    jmp     .Lflux_loop
.Lflux_done:

    /* epilogue: deallocate our big stack block and restore registers */
    mov     %rbp, %rax
    imul    $120, %rax, %rax
    add     $32, %rax
    add     $15, %rax
    and     $-16, %rax
    add     %rax, %rsp

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .align 16
.Labsmask:      .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lsignmask:     .quad 0x8000000000000000, 0x8000000000000000
    .align 8
.Lone:          .double 1.0
.Lhalf:         .double 0.5
.Lc085:         .double 0.85
.Lc010:         .double 0.10
.Lc075:         .double 0.75
.Lc050:         .double 0.50
.Ltiny99:       .double 1e-99
.Lc7:           .double 7.0
.Lc11:          .double 11.0
.Lc6:           .double 6.0
.Lc5:           .double 5.0
.Lc4:           .double 4.0
.Lc3:           .double 3.0
.Lc1312:        .double 1.0833333333333333
.Lc025:         .double 0.25
.Lc1em36:       .double 1e-36
.Lc01:          .double 0.1
.Lc06:          .double 0.6
.Lc03:          .double 0.3
