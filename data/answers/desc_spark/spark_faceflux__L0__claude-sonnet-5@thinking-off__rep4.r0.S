/* spark_faceflux.S
 * x86-64 GNU as, AT&T syntax, SysV ABI, SSE2 only (scalar doubles).
 */
    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

/* ---- stack frame layout for locals (all relative to rbp) ----
 * We use a large fixed frame with [rbp - off] slots.
 * Arguments (from SysV):
 *   rdi = n (long)
 *   rsi = q (double*)
 *   rdx = shock (long*)
 *   rcx = hybrid (long)
 *   xmm0 = tiny
 *   xmm1 = smalldens
 *   xmm2 = smallpres
 *   xmm3 = cvisc
 *   r8  = flux (double*)  (passed in reg per SysV: 7th int arg... wait)
 *
 * Actually per SysV: integer/pointer args go in rdi,rsi,rdx,rcx,r8,r9 in order
 * they appear, and float args go in xmm0..xmm7 in order they appear,
 * independently. So:
 *  rdi = n
 *  rsi = q
 *  rdx = shock
 *  rcx = hybrid
 *  xmm0 = tiny
 *  xmm1 = smalldens
 *  xmm2 = smallpres
 *  xmm3 = cvisc
 *  r8 = flux
 */

    .equ G, 4

/* local variable offsets (negative from rbp), we'll just allocate a big block */
    .equ LOC_SIZE, 1024

spark_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $LOC_SIZE, %rsp
    and     $-32, %rsp        /* align stack to 32 for safety */

    /* Save arguments into stable locations */
    /* n */
    mov     %rdi, -8(%rbp)
    /* q */
    mov     %rsi, -16(%rbp)
    /* shock */
    mov     %rdx, -24(%rbp)
    /* hybrid */
    mov     %rcx, -32(%rbp)
    /* flux */
    mov     %r8, -40(%rbp)
    /* tiny, smalldens, smallpres, cvisc */
    movsd   %xmm0, -48(%rbp)
    movsd   %xmm1, -56(%rbp)
    movsd   %xmm2, -64(%rbp)
    movsd   %xmm3, -72(%rbp)

    /* prevp[7], qm[7], qp[7] arrays */
    /* prevp: -200(%rbp) .. -200+56 */
    /* qm:    -300(%rbp) .. */
    /* qp:    -400(%rbp) .. */
    /* We'll just use fixed offsets. */

    /* loop variable c in -500(%rbp) as long */
    movq    $-1, -500(%rbp)

.Lc_loop:
    mov     -500(%rbp), %rax
    cmp     -8(%rbp), %rax
    jg      .Lc_loop_end

    /* compute flattening(q, c) -> xmm_f, store in -600(%rbp) */
    call_flattening_inline:
    /* inline call to flattening: args rax=c already */
    mov     %rax, %r12             /* r12 = c, keep across */
    call    flattening_fn
    movsd   %xmm0, -600(%rbp)

    /* call reconstruct(q, c, f, smalldens, smallpres, qm_ptr, qp_ptr) */
    mov     %r12, %rax
    movsd   -600(%rbp), %xmm0
    lea     -300(%rbp), %r10       /* qm */
    lea     -400(%rbp), %r11       /* qp */
    call    reconstruct_fn

    /* if (c >= 0) do flux computation */
    cmp     $0, %r12
    jl      .Lskip_flux

    /* a = &Q(c-1,0), b = &Q(c,0) */
    mov     -16(%rbp), %rbx        /* q */
    mov     %r12, %rax
    dec     %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    lea     (%rbx, %rax, 8), %r13  /* r13 = a pointer */

    mov     %r12, %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    lea     (%rbx, %rax, 8), %r14  /* r14 = b pointer */

    /* F = flux + 5*c */
    mov     -40(%rbp), %rbx
    mov     %r12, %rax
    imul    $5, %rax, %rax
    lea     (%rbx, %rax, 8), %r15  /* r15 = F pointer */

    /* determine hll flag: hybrid && (shock[c]|| shock[c+1]) */
    mov     -32(%rbp), %rax
    xor     %ecx, %ecx
    test    %rax, %rax
    jz      .Lhll_zero
    mov     -24(%rbp), %rdx
    /* shock index: shock[c+1] corresponds to cell c (since shock[i+1]=cell i) */
    mov     %r12, %rax
    inc     %rax
    mov     (%rdx, %rax, 8), %rcx   /* shock[c+1] = cell c */
    mov     %r12, %rax
    mov     (%rdx, %rax, 8), %rsi   /* shock[c] corresponds to cell c-1, but we need shock[c+1+1]? */
    /* Wait: shock[i+1] for cell i. We need shock[c] (cell c) and shock[c+1](cell c+1) per the C code: shock[c] || shock[c+1] uses array indices c and c+1 directly (0-based into the shock array as given), matching long shock[n+2], index range 0..n+1 corresponds to cell -1..n. shock[c] means array index c -> but array is declared with n+2 elements indexed 0..n+1, and the problem statement says shock[i+1] is for cell i. In the C snippet, it directly indexes shock[c] and shock[c+1] (c ranges 0..n). So shock[c] = cell c-1, shock[c+1] = cell c. We just do literal array accesses as in the given code. */
    mov     -24(%rbp), %rdx
    mov     %r12, %rax
    mov     (%rdx, %rax, 8), %rcx    /* shock[c] */
    mov     %r12, %rax
    inc     %rax
    mov     (%rdx, %rax, 8), %rsi    /* shock[c+1] */
    or      %rsi, %rcx
    test    %rcx, %rcx
    jz      .Lhll_zero
    mov     $1, %ecx
    jmp     .Lhll_done
.Lhll_zero:
    xor     %ecx, %ecx
.Lhll_done:
    mov     %ecx, -608(%rbp)   /* hll flag */

    /* call riemann(prevp, qm, hll, tiny, F) */
    lea     -200(%rbp), %rdi   /* L = prevp */
    lea     -300(%rbp), %rsi   /* R = qm */
    mov     -608(%rbp), %edx
    movsd   -48(%rbp), %xmm0   /* tiny */
    mov     %r15, %rcx         /* F ptr -- but riemann signature uses F as 5th double* param in rdi/rsi/... Let's define our own ABI for the helper. */
    call    riemann_fn

    /* now add viscosity terms */
    /* d = -(b[VELX] - a[VELX]) */
    movsd   8(%r14), %xmm1     /* b[VELX] */
    movsd   8(%r13), %xmm2     /* a[VELX] */
    subsd   %xmm2, %xmm1       /* b-a */
    xorpd   .Lsignmask(%rip), %xmm1  /* negate -> d = -(b-a) */
    /* d in xmm1 */
    xorpd   %xmm0, %xmm0
    maxsd   %xmm1, %xmm0       /* xmm0 = max(d,0)?? careful: maxsd xmm1,xmm0 computes max(xmm0,xmm1) into xmm0 */
    /* we want max(d, 0.0): */
    movsd   %xmm1, %xmm3
    xorpd   %xmm4, %xmm4
    maxsd   %xmm4, %xmm3       /* xmm3 = max(d,0) */
    movsd   -72(%rbp), %xmm5   /* cvisc */
    mulsd   %xmm3, %xmm5       /* avisc = cvisc*max(d,0) */
    movsd   %xmm5, -616(%rbp)  /* avisc */

    /* ea = a_dens*0.5*(ax^2+ay^2+az^2) + a_rhoe */
    movsd   (%r13), %xmm0      /* a.dens */
    movsd   8(%r13), %xmm1     /* a.velx */
    movsd   16(%r13), %xmm2    /* a.vely */
    movsd   24(%r13), %xmm3    /* a.velz */
    mulsd   %xmm1, %xmm1
    mulsd   %xmm2, %xmm2
    mulsd   %xmm3, %xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1       /* sum squares */
    mulsd   %xmm0, %xmm1       /* dens * sumsq */
    mov     $0x3FE0000000000000, %rax  /* 0.5 */
    movq    %rax, %xmm4
    mulsd   %xmm4, %xmm1       /* *0.5 */
    movsd   48(%r13), %xmm2    /* a.rhoe (index 6) */
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -624(%rbp)  /* ea */

    movsd   (%r14), %xmm0      /* b.dens */
    movsd   8(%r14), %xmm1     /* b.velx */
    movsd   16(%r14), %xmm2    /* b.vely */
    movsd   24(%r14), %xmm3    /* b.velz */
    mulsd   %xmm1, %xmm1
    mulsd   %xmm2, %xmm2
    mulsd   %xmm3, %xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   %xmm0, %xmm1
    movq    %rax, %xmm4         /* 0.5 bits still in rax */
    mulsd   %xmm4, %xmm1
    movsd   48(%r14), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -632(%rbp)   /* eb */

    /* F[0] += avisc*(a.dens - b.dens) */
    movsd   (%r13), %xmm0
    movsd   (%r14), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   -616(%rbp), %xmm0
    movsd   (%r15), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r15)

    /* F[1] += avisc*(a.dens*a.velx - b.dens*b.velx) */
    movsd   (%r13), %xmm0
    mulsd   8(%r13), %xmm0
    movsd   (%r14), %xmm1
    mulsd   8(%r14), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   -616(%rbp), %xmm0
    movsd   8(%r15), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%r15)

    /* F[2] += avisc*(a.dens*a.vely - b.dens*b.vely) */
    movsd   (%r13), %xmm0
    mulsd   16(%r13), %xmm0
    movsd   (%r14), %xmm1
    mulsd   16(%r14), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   -616(%rbp), %xmm0
    movsd   16(%r15), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%r15)

    /* F[3] += avisc*(a.dens*a.velz - b.dens*b.velz) */
    movsd   (%r13), %xmm0
    mulsd   24(%r13), %xmm0
    movsd   (%r14), %xmm1
    mulsd   24(%r14), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   -616(%rbp), %xmm0
    movsd   24(%r15), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%r15)

    /* F[4] += avisc*(ea - eb) */
    movsd   -624(%rbp), %xmm0
    movsd   -632(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   -616(%rbp), %xmm0
    movsd   32(%r15), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%r15)

.Lskip_flux:
    /* prevp[v] = qp[v] for v in 0..6 */
    lea     -200(%rbp), %rdi
    lea     -400(%rbp), %rsi
    mov     $7, %ecx
.Lcopy_prevp:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    add     $8, %rdi
    add     $8, %rsi
    dec     %ecx
    jnz     .Lcopy_prevp

    /* c++ */
    mov     -500(%rbp), %rax
    inc     %rax
    mov     %rax, -500(%rbp)
    jmp     .Lc_loop

.Lc_loop_end:
    add     $LOC_SIZE, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    mov     %rbp, %rsp
    pop     %rbp
    ret

    .size spark_faceflux, .-spark_faceflux

/* ============================================================
 * flattening_fn: computes flattening(q, c)
 * Input: rax = c (long), uses -16(%rbp) as q pointer (global frame)
 * Output: xmm0 = result
 * This is a "helper" that shares the caller's stack frame (not a
 * true function per SysV ABI call, but we call it with `call`,
 * so it must preserve rbp-relative addressing of caller frame).
 * It uses rbp from caller (same frame), and must not disturb
 * registers r12-r15, rbx (callee-saved) beyond use, and must
 * balance its own stack usage (push/pop equally) since it's
 * entered via `call`.
 * ============================================================ */
flattening_fn:
    /* local scratch area beyond main locals: -700(%rbp) onward, enough space */
    /* m stored in -700, loop ii from c-1 to c+1 */
    mov     $0x3FF0000000000000, %r9     /* 1.0 bits */
    movq    %r9, %xmm0
    movsd   %xmm0, -700(%rbp)             /* m = 1.0 */

    mov     %rax, %r8            /* r8 = c */
    mov     %r8, %r10
    dec     %r10                 /* r10 = c-1 = ii start */
    mov     %r8, %r11
    inc     %r11                 /* r11 = c+1 = ii end */

.Lflat_loop:
    cmp     %r11, %r10
    jg      .Lflat_done

    /* ii = r10 */
    mov     -16(%rbp), %rbx      /* q */

    /* idx helper: Q(ii+k, v) = q[7*(ii+k+G)+v] */
    /* dp = Q(ii+1,PRES) - Q(ii-1,PRES) */
    mov     %r10, %rax
    inc     %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    add     $4, %rax             /* PRES index=4 */
    movsd   (%rbx, %rax, 8), %xmm1

    mov     %r10, %rax
    dec     %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    add     $4, %rax
    movsd   (%rbx, %rax, 8), %xmm2
    subsd   %xmm2, %xmm1          /* dp */
    movsd   %xmm1, -710(%rbp)     /* dp */

    /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
    mov     %r10, %rax
    add     $2, %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    add     $4, %rax
    movsd   (%rbx, %rax, 8), %xmm1

    mov     %r10, %rax
    sub     $2, %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    add     $4, %rax
    movsd   (%rbx, %rax, 8), %xmm2
    subsd   %xmm2, %xmm1          /* dp2 */
    movsd   %xmm1, -720(%rbp)

    /* ad = fabs(dp) */
    movsd   -710(%rbp), %xmm0
    movsd   .Lfabsmask(%rip), %xmm3
    andpd   %xmm3, %xmm0
    movsd   %xmm0, -730(%rbp)     /* ad */

    /* ad2 = fabs(dp2) */
    movsd   -720(%rbp), %xmm0
    andpd   %xmm3, %xmm0
    movsd   %xmm0, -740(%rbp)     /* ad2 */

    /* beta = ad / max(ad2, 1e-99) */
    movsd   -740(%rbp), %xmm0
    movsd   .Leps99(%rip), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   -730(%rbp), %xmm1
    divsd   %xmm0, %xmm1          /* beta = ad/den */
    movsd   %xmm1, -750(%rbp)

    /* z = ad / (Q(ii,GAMC)*Q(ii,PRES)) */
    mov     %r10, %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    add     $5, %rax              /* GAMC index=5 */
    movsd   (%rbx, %rax, 8), %xmm0  /* GAMC */
    mov     %r10, %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    add     $4, %rax              /* PRES */
    movsd   (%rbx, %rax, 8), %xmm1
    mulsd   %xmm1, %xmm0           /* gamc*pres */
    movsd   -730(%rbp), %xmm1
    divsd   %xmm0, %xmm1           /* z = ad/(gamc*pres) */
    movsd   %xmm1, -760(%rbp)      /* z */

    /* f = (0.85 - beta) / 0.1 */
    movsd   .Lc085(%rip), %xmm0
    movsd   -750(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .Linv01(%rip), %xmm1   /* 1/(0.85-0.75)=10.0 */
    mulsd   %xmm1, %xmm0           /* f */
    /* clamp f to <=1.0 */
    movsd   .Lone(%rip), %xmm1
    minsd   %xmm1, %xmm0
    /* clamp f to >=0.0 */
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm0
    movsd   %xmm0, -770(%rbp)      /* f */

    /* if Q(ii+1,VELX) < Q(ii-1,VELX) */
    mov     %r10, %rax
    inc     %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    add     $1, %rax               /* VELX index=1 */
    movsd   (%rbx, %rax, 8), %xmm0  /* v(ii+1) */

    mov     %r10, %rax
    dec     %rax
    add     $G, %rax
    imul    $7, %rax, %rax
    add     $1, %rax
    movsd   (%rbx, %rax, 8), %xmm1  /* v(ii-1) */

    comisd  %xmm1, %xmm0           /* compare v(ii+1) vs v(ii-1) */
    jae     .Lflat_else            /* if v(ii+1) >= v(ii-1): f = 1.0 */

    /* fz = (0.75 - z)/0.5 */
    movsd   .Lc075(%rip), %xmm0
    movsd   -760(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .Linv05(%rip), %xmm1   /* 1/(0.75-0.25)=2.0 */
    mulsd   %xmm1, %xmm0
    movsd   .Lone(%rip), %xmm1
    minsd   %xmm1, %xmm0
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm0           /* fz clamped */
    /* f = max(f, fz) */
    movsd   -770(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -770(%rbp)
    jmp     .Lflat_minupdate

.Lflat_else:
    movsd   .Lone(%rip), %xmm0
    movsd   %xmm0, -770(%rbp)

.Lflat_minupdate:
    /* m = min(m, f) */
    movsd   -700(%rbp), %xmm0
    movsd   -770(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -700(%rbp)

    inc     %r10
    jmp     .Lflat_loop

.Lflat_done:
    movsd   -700(%rbp), %xmm0
    ret

/* ============================================================
 * reconstruct_fn
 * Inputs on entry:
 *   rax = c (i)
 *   xmm0 = f
 *   r10 = qm pointer (output)
 *   r11 = qp pointer (output)
 * Uses -16(%rbp) as q
 * smalldens at -56(%rbp), smallpres at -64(%rbp)
 * ============================================================ */
reconstruct_fn:
    movsd   %xmm0, -800(%rbp)   /* save f */
    mov     %rax, -808(%rbp)    /* save i (as qword) */
    mov     %r10, -816(%rbp)    /* save qm ptr */
    mov     %r11, -824(%rbp)    /* save qp ptr */

    xor     %r9, %r9            /* v = 0 */
.Lrecon_vloop:
    cmp     $7, %r9
    jge     .Lrecon_done

    mov     -16(%rbp), %rbx     /* q */
    mov     -808(%rbp), %rax    /* i */

    /* s0 = Q(i-2,v) */
    mov     %rax, %rcx
    sub     $2, %rcx
    add     $G, %rcx
    imul    $7, %rcx, %rcx
    add     %r9, %rcx
    movsd   (%rbx, %rcx, 8), %xmm0
    movsd   %xmm0, -840(%rbp)   /* s0 */

    /* s1 = Q(i-1,v) */
    mov     %rax, %rcx
    sub     $1, %rcx
    add     $G, %rcx
    imul    $7, %rcx, %rcx
    add     %r9, %rcx
    movsd   (%rbx, %rcx, 8), %xmm0
    movsd   %xmm0, -848(%rbp)   /* s1 */

    /* s2 = Q(i,v) */
    mov     %rax, %rcx
    add     $G, %rcx
    imul    $7, %rcx, %rcx
    add     %r9, %rcx
    movsd   (%rbx, %rcx, 8), %xmm0
    movsd   %xmm0, -856(%rbp)   /* s2 */

    /* s3 = Q(i+1,v) */
    mov     %rax, %rcx
    add     $1, %rcx
    add     $G, %rcx
    imul    $7, %rcx, %rcx
    add     %r9, %rcx
    movsd   (%rbx, %rcx, 8), %xmm0
    movsd   %xmm0, -864(%rbp)   /* s3 */

    /* s4 = Q(i+2,v) */
    mov     %rax, %rcx
    add     $2, %rcx
    add     $G, %rcx
    imul    $7, %rcx, %rcx
    add     %r9, %rcx
    movsd   (%rbx, %rcx, 8), %xmm0
    movsd   %xmm0, -872(%rbp)   /* s4 */

    /* t = s0 - 2*s1 + s2 ; u = s0 - 4*s1 + 3*s2 ; b1 = 13/12*t^2 + 0.25*u^2 */
    movsd   -840(%rbp), %xmm0   /* s0 */
    movsd   -848(%rbp), %xmm1   /* s1 */
    movsd   .Ltwo(%rip), %xmm2
    mulsd   %xmm1, %xmm2        /* 2*s1 */
    subsd   %xmm2, %xmm0        /* s0 - 2*s1 */
    movsd   -856(%rbp), %xmm2   /* s2 */
    addsd   %xmm2, %xmm0        /* t */
    movsd   %xmm0, -880(%rbp)   /* t */

    movsd   -840(%rbp), %xmm0
    movsd   .Lfour(%rip), %xmm3
    mulsd   %xmm1, %xmm3        /* 4*s1 */
    subsd   %xmm3, %xmm0        /* s0-4*s1 */
    movsd   .Lthree(%rip), %xmm4
    mulsd   %xmm2, %xmm4        /* 3*s2 */
    addsd   %xmm4, %xmm0        /* u */
    movsd   %xmm0, -888(%rbp)   /* u */

    movsd   -880(%rbp), %xmm0
    mulsd   %xmm0, %xmm0        /* t^2 */
    movsd   .Lr1312(%rip), %xmm1
    mulsd   %xmm1, %xmm0        /* 13/12*t^2 */
    movsd   -888(%rbp), %xmm1
    mulsd   %xmm1, %xmm1        /* u^2 */
    movsd   .Lquarter(%rip), %xmm2
    mulsd   %xmm2, %xmm1        /* 0.25*u^2 */
    addsd   %xmm1, %xmm0        /* b1 */
    movsd   %xmm0, -896(%rbp)   /* b1 */

    /* t = s1-2*s2+s3; u = s1-s3; b2 = 13/12*t^2+0.25*u^2 */
    movsd   -848(%rbp), %xmm0   /* s1 */
    movsd   -856(%rbp), %xmm1   /* s2 */
    movsd   .Ltwo(%rip), %xmm2
    mulsd   %xmm1, %xmm2
    subsd   %xmm2, %xmm0
    movsd   -864(%rbp), %xmm3   /* s3 */
    addsd   %xmm3, %xmm0        /* t */
    movsd   %xmm0, -880(%rbp)

    movsd   -848(%rbp), %xmm0
    subsd   %xmm3, %xmm0        /* u = s1-s3 */
    movsd   %xmm0, -888(%rbp)

    movsd   -880(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   .Lr1312(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -888(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   .Lquarter(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -904(%rbp)   /* b2 */

    /* t = s2-2*s3+s4; u = 3*s2-4*s3+s4; b3 = ... */
    movsd   -856(%rbp), %xmm0   /* s2 */
    movsd   -864(%rbp), %xmm1   /* s3 */
    movsd   .Ltwo(%rip), %xmm2
    mulsd   %xmm1, %xmm2
    subsd   %xmm2, %xmm0
    movsd   -872(%rbp), %xmm3   /* s4 */
    addsd   %xmm3, %xmm0        /* t */
    movsd   %xmm0, -880(%rbp)

    movsd   .Lthree(%rip), %xmm0
    mulsd   -856(%rbp), %xmm0   /* 3*s2 */
    movsd   .Lfour(%rip), %xmm4
    mulsd   %xmm1, %xmm4        /* 4*s3 */
    subsd   %xmm4, %xmm0        /* 3*s2-4*s3 */
    addsd   %xmm3, %xmm0        /* + s4 = u */
    movsd   %xmm0, -888(%rbp)

    movsd   -880(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   .Lr1312(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -888(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   .Lquarter(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -912(%rbp)   /* b3 */

    /* tau = fabs(b1-b3) */
    movsd   -896(%rbp), %xmm0
    movsd   -912(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .Lfabsmask(%rip), %xmm2
    andpd   %xmm2, %xmm0
    movsd   %xmm0, -920(%rbp)   /* tau */

    /* b1 = 1 + tau/(b1+1e-36) */
    movsd   -896(%rbp), %xmm0
    addsd   .Lem36(%rip), %xmm0
    movsd   -920(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   %xmm1, -896(%rbp)   /* b1' */

    movsd   -904(%rbp), %xmm0
    addsd   .Lem36(%rip), %xmm0
    movsd   -920(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   %xmm1, -904(%rbp)   /* b2' */

    movsd   -912(%rbp), %xmm0
    addsd   .Lem36(%rip), %xmm0
    movsd   -920(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   %xmm1, -912(%rbp)   /* b3' */

    /* ---- up computation ---- */
    movsd   .Lp01(%rip), %xmm0
    mulsd   -896(%rbp), %xmm0   /* a1 = 0.1*b1 */
    movsd   %xmm0, -928(%rbp)
    movsd   .Lp06(%rip), %xmm0
    mulsd   -904(%rbp), %xmm0   /* a2 = 0.6*b2 */
    movsd   %xmm0, -936(%rbp)
    movsd   .Lp03(%rip), %xmm0
    mulsd   -912(%rbp), %xmm0   /* a3 = 0.3*b3 */
    movsd   %xmm0, -944(%rbp)

    movsd   -928(%rbp), %xmm0
    addsd   -936(%rbp), %xmm0
    addsd   -944(%rbp), %xmm0
    movsd   .Lone(%rip), %xmm1
    divsd   %xmm0, %xmm1        /* inv */
    movsd   %xmm1, -952(%rbp)

    /* poly1 = 2/6*s0 -7/6*s1 + 11/6*s2 */
    movsd   .Lc26(%rip), %xmm0
    mulsd   -840(%rbp), %xmm0
    movsd   .Cm76(%rip), %xmm1
    mulsd   -848(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lc116(%rip), %xmm1
    mulsd   -856(%rbp), %xmm1
    addsd   %xmm1, %xmm0        /* poly1 */
    mulsd   -928(%rbp), %xmm0   /* a1*poly1 */
    mulsd   -952(%rbp), %xmm0   /* inv*a1*poly1 */
    movsd   %xmm0, -960(%rbp)   /* term1 */

    /* poly2 = -1/6*s1 + 5/6*s2 + 2/6*s3 */
    movsd   .Cm16(%rip), %xmm0
    mulsd   -848(%rbp), %xmm0
    movsd   .Lc56(%rip), %xmm1
    mulsd   -856(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lc26(%rip), %xmm1
    mulsd   -864(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   -936(%rbp), %xmm0
    mulsd   -952(%rbp), %xmm0
    movsd   %xmm0, -968(%rbp)   /* term2 */

    /* poly3 = 2/6*s2 + 5/6*s3 - 1/6*s4 */
    movsd   .Lc26(%rip), %xmm0
    mulsd   -856(%rbp), %xmm0
    movsd   .Lc56(%rip), %xmm1
    mulsd   -864(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Cm16(%rip), %xmm1
    mulsd   -872(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   -944(%rbp), %xmm0
    mulsd   -952(%rbp), %xmm0
    movsd   %xmm0, -976(%rbp)   /* term3 */

    movsd   -960(%rbp), %xmm0
    addsd   -968(%rbp), %xmm0
    addsd   -976(%rbp), %xmm0   /* up (before blend) */

    /* up = f*up + (1-f)*s2 */
    movsd   -800(%rbp), %xmm1   /* f */
    mulsd   %xmm1, %xmm0        /* f*up */
    movsd   .Lone(%rip), %xmm2
    subsd   %xmm1, %xmm2        /* 1-f */
    mulsd   -856(%rbp), %xmm2   /* (1-f)*s2 */
    addsd   %xmm2, %xmm0        /* up final */
    movsd   %xmm0, -984(%rbp)   /* up */

    /* ---- um computation ---- */
    movsd   .Lp03(%rip), %xmm0
    mulsd   -896(%rbp), %xmm0   /* a1 = 0.3*b1 */
    movsd   %xmm0, -928(%rbp)
    movsd   .Lp06(%rip), %xmm0
    mulsd   -904(%rbp), %xmm0   /* a2 = 0.6*b2 */
    movsd   %xmm0, -936(%rbp)
    movsd   .Lp01(%rip), %xmm0
    mulsd   -912(%rbp), %xmm0   /* a3 = 0.1*b3 */
    movsd   %xmm0, -944(%rbp)

    movsd   -928(%rbp), %xmm0
    addsd   -936(%rbp), %xmm0
    addsd   -944(%rbp), %xmm0
    movsd   .Lone(%rip), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -952(%rbp)   /* inv */

    /* poly1 = -1/6*s0 + 5/6*s1 + 2/6*s2 */
    movsd   .Cm16(%rip), %xmm0
    mulsd   -840(%rbp), %xmm0
    movsd   .Lc56(%rip), %xmm1
    mulsd   -848(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lc26(%rip), %xmm1
    mulsd   -856(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   -928(%rbp), %xmm0
    mulsd   -952(%rbp), %xmm0
    movsd   %xmm0, -960(%rbp)

    /* poly2 = 2/6*s1 + 5/6*s2 - 1/6*s3 */
    movsd   .Lc26(%rip), %xmm0
    mulsd   -848(%rbp), %xmm0
    movsd   .Lc56(%rip), %xmm1
    mulsd   -856(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Cm16(%rip), %xmm1
    mulsd   -864(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   -936(%rbp), %xmm0
    mulsd   -952(%rbp), %xmm0
    movsd   %xmm0, -968(%rbp)

    /* poly3 = 11/6*s2 -7/6*s3 + 2/6*s4 */
    movsd   .Lc116(%rip), %xmm0
    mulsd   -856(%rbp), %xmm0
    movsd   .Cm76(%rip), %xmm1
    mulsd   -864(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lc26(%rip), %xmm1
    mulsd   -872(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   -944(%rbp), %xmm0
    mulsd   -952(%rbp), %xmm0
    movsd   %xmm0, -976(%rbp)

    movsd   -960(%rbp), %xmm0
    addsd   -968(%rbp), %xmm0
    addsd   -976(%rbp), %xmm0   /* um pre-blend */

    movsd   -800(%rbp), %xmm1   /* f */
    mulsd   %xmm1, %xmm0
    movsd   .Lone(%rip), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   -856(%rbp), %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -992(%rbp)   /* um */

    /* if (up-s2)*(s2-um) <= 0: up=um=s2 */
    movsd   -984(%rbp), %xmm0
    movsd   -856(%rbp), %xmm1
    subsd   %xmm1, %xmm0        /* up - s2 */
    movsd   -856(%rbp), %xmm2
    movsd   -992(%rbp), %xmm3
    subsd   %xmm3, %xmm2        /* s2 - um */
    mulsd   %xmm2, %xmm0        /* product */
    xorpd   %xmm4, %xmm4
    comisd  %xmm4, %xmm0        /* compare product vs 0 */
    ja      .Lrecon_nosnap      /* product > 0 -> keep */
    /* else snap */
    movsd   -856(%rbp), %xmm0
    movsd   %xmm0, -984(%rbp)   /* up = s2 */
    movsd   %xmm0, -992(%rbp)   /* um = s2 */
.Lrecon_nosnap:

    /* store qp[v] = up, qm[v] = um */
    mov     -824(%rbp), %r11    /* qp ptr */
    mov     -816(%rbp), %r10    /* qm ptr */
    movsd   -984(%rbp), %xmm0
    movsd   %xmm0, (%r11, %r9, 8)
    movsd   -992(%rbp), %xmm0
    movsd   %xmm0, (%r10, %r9, 8)

    inc     %r9
    jmp     .Lrecon_vloop

.Lrecon_done:
    /* clamp qp[DENS], qp[PRES], qm[DENS], qm[PRES] */
    mov     -824(%rbp), %r11
    mov     -816(%rbp), %r10
    movsd   -56(%rbp), %xmm5     /* smalldens */
    movsd   -64(%rbp), %xmm6     /* smallpres */

    movsd   (%r11), %xmm0        /* qp[DENS] */
    maxsd   %xmm5, %xmm0
    movsd   %xmm0, (%r11)
    movsd   32(%r11), %xmm0      /* qp[PRES] idx4 */
    maxsd   %xmm6, %xmm0
    movsd   %xmm0, 32(%r11)

    movsd   (%r10), %xmm0
    maxsd   %xmm5, %xmm0
    movsd   %xmm0, (%r10)
    movsd   32(%r10), %xmm0
    maxsd   %xmm6, %xmm0
    movsd   %xmm0, 32(%r10)

    ret

/* ============================================================
 * riemann_fn
 * Inputs: rdi = L ptr, rsi = R ptr, edx = hll flag, xmm0 = tiny, rcx = F ptr
 * ============================================================ */
riemann_fn:
    mov     %rdi, -1000(%rbp)   /* L */
    mov     %rsi, -1008(%rbp)   /* R */
    mov     %edx, -1016(%rbp)   /* hll */
    movsd   %xmm0, -1024(%rbp)  /* tiny */
    mov     %rcx, -1032(%rbp)   /* F */

    mov     -1000(%rbp), %rax
    movsd   (%rax), %xmm0        /* rL */
    movsd   8(%rax), %xmm1       /* uL */
    movsd   32(%rax), %xmm2      /* pL */
    mov     -1008(%rbp), %rax
    movsd   (%rax), %xmm3        /* rR */
    movsd   8(%rax), %xmm4       /* uR */
    movsd   32(%rax), %xmm5      /* pR */

    movsd   %xmm0, -1040(%rbp)   /* rL */
    movsd   %xmm1, -1048(%rbp)   /* uL */
    movsd   %xmm2, -1056(%rbp)   /* pL */
    movsd   %xmm3, -1064(%rbp)   /* rR */
    movsd   %xmm4, -1072(%rbp)   /* uR */
    movsd   %xmm5, -1080(%rbp)   /* pR */

    /* check tiny conditions: (rL<tiny && rL>0) etc. -> zero flux */
    xorpd   %xmm6, %xmm6         /* 0.0 */
    movsd   -1024(%rbp), %xmm7   /* tiny */

    /* rL check */
    movsd   -1040(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    setb    %al                   /* rL<tiny */
    comisd  %xmm6, %xmm0
    seta    %cl                   /* rL>0 */
    and     %al, %cl
    movzbl  %cl, %r8d

    movsd   -1064(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    setb    %al
    comisd  %xmm6, %xmm0
    seta    %cl
    and     %al, %cl
    movzbl  %cl, %r9d
    or      %r9d, %r8d

    movsd   -1056(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    setb    %al
    comisd  %xmm6, %xmm0
    seta    %cl
    and     %al, %cl
    movzbl  %cl, %r9d
    or      %r9d, %r8d

    movsd   -1080(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    setb    %al
    comisd  %xmm6, %xmm0
    seta    %cl
    and     %al, %cl
    movzbl  %cl, %r9d
    or      %r9d, %r8d

    test    %r8d, %r8d
    jz      .Lriemann_normal
    /* zero flux */
    mov     -1032(%rbp), %rax
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rax)
    movsd   %xmm0, 8(%rax)
    movsd   %xmm0, 16(%rax)
    movsd   %xmm0, 24(%rax)
    movsd   %xmm0, 32(%rax)
    ret

.Lriemann_normal:
    /* cL = sqrt(L.GAMC*pL/rL) */
    mov     -1000(%rbp), %rax
    movsd   40(%rax), %xmm0      /* L.GAMC idx5 */
    mulsd   -1056(%rbp), %xmm0   /* *pL */
    movsd   -1040(%rbp), %xmm1   /* rL */
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -1088(%rbp)   /* cL */

    mov     -1008(%rbp), %rax
    movsd   40(%rax), %xmm0
    mulsd   -1080(%rbp), %xmm0
    movsd   -1064(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -1096(%rbp)   /* cR */

    /* SL = min(uL-cL, uR-cR) */
    movsd   -1048(%rbp), %xmm0
    subsd   -1088(%rbp), %xmm0   /* uL-cL */
    movsd   -1072(%rbp), %xmm1
    subsd   -1096(%rbp), %xmm1   /* uR-cR */
    movsd   %xmm0, %xmm2
    minsd   %xmm1, %xmm2
    movsd   %xmm2, -1104(%rbp)   /* SL */

    /* SR = max(uL+cL, uR+cR) */
    movsd   -1048(%rbp), %xmm0
    addsd   -1088(%rbp), %xmm0
    movsd   -1072(%rbp), %xmm1
    addsd   -1096(%rbp), %xmm1
    movsd   %xmm0, %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, -1112(%rbp)   /* SR */

    /* load L,R full 7 values for velocities, rhoe */
    mov     -1000(%rbp), %rbx
    movsd   8(%rbx), %xmm0   /* L.VELX */
    movsd   16(%rbx), %xmm1  /* L.VELY */
    movsd   24(%rbx), %xmm2  /* L.VELZ */
    mulsd   %xmm0, %xmm0
    mulsd   %xmm1, %xmm1
    mulsd   %xmm2, %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -1120(%rbp)  /* u2L */

    mov     -1008(%rbp), %rbx
    movsd   8(%rbx), %xmm0
    movsd   16(%rbx), %xmm1
    movsd   24(%rbx), %xmm2
    mulsd   %xmm0, %xmm0
    mulsd   %xmm1, %xmm1
    mulsd   %xmm2, %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -1128(%rbp)  /* u2R */

    /* UL[0..4] at -1200.., UR at -1280.., FL at -1360.., FR at -1440.. */
    mov     -1000(%rbp), %rbx
    movsd   -1040(%rbp), %xmm0   /* rL */
    movsd   %xmm0, -1200(%rbp)   /* UL0 */
    movsd   8(%rbx), %xmm1       /* L.VELX */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -1192(%rbp)   /* UL1 */
    movsd   16(%rbx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -1184(%rbp)   /* UL2 */
    movsd   24(%rbx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -1176(%rbp)   /* UL3 */
    movsd   -1120(%rbp), %xmm1   /* u2L */
    mulsd   %xmm0, %xmm1         /* rL*u2L */
    movsd   .Lhalf(%rip), %xmm2
    mulsd   %xmm2, %xmm1         /* 0.5*rL*u2L */
    movsd   48(%rbx), %xmm2      /* L.RHOE idx6 */
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -1168(%rbp)   /* UL4 */

    mov     -1008(%rbp), %rbx
    movsd   -1064(%rbp), %xmm0   /* rR */
    movsd   %xmm0, -1280(%rbp)
    movsd   8(%rbx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -1272(%rbp)
    movsd   16(%rbx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -1264(%rbp)
    movsd   24(%rbx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -1256(%rbp)
    movsd   -1128(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   .Lhalf(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   48(%rbx), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -1248(%rbp)   /* UR4 */

    /* FL */
    movsd   -1040(%rbp), %xmm0   /* rL */
    movsd   -1048(%rbp), %xmm1   /* uL */
    mulsd   %xmm1, %xmm0         /* rL*uL = FL0 */
    movsd   %xmm0, -1360(%rbp)
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2         /* FL0*uL */
    addsd   -1056(%rbp), %xmm2   /* +pL */
    movsd   %xmm2, -1352(%rbp)   /* FL1 */
    mov     -1000(%rbp), %rbx
    movsd   -1360(%rbp), %xmm2
    movsd   16(%rbx), %xmm3      /* L.VELY */
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, -1344(%rbp)   /* FL2 */
    movsd   -1360(%rbp), %xmm2
    movsd   24(%rbx), %xmm3      /* L.VELZ */
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, -1336(%rbp)   /* FL3 */
    movsd   -1168(%rbp), %xmm2   /* UL4 */
    addsd   -1056(%rbp), %xmm2   /* +pL */
    mulsd   -1048(%rbp), %xmm2   /* *uL */
    movsd   %xmm2, -1328(%rbp)   /* FL4 */

    /* FR */
    movsd   -1064(%rbp), %xmm0
    movsd   -1072(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1440(%rbp)   /* FR0 */
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   -1080(%rbp), %xmm2
    movsd   %xmm2, -1432(%rbp)   /* FR1 */
    mov     -1008(%rbp), %rbx
    movsd   -1440(%rbp), %xmm2
    movsd   16(%rbx), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, -1424(%rbp)   /* FR2 */
    movsd   -1440(%rbp), %xmm2
    movsd   24(%rbx), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, -1416(%rbp)   /* FR3 */
    movsd   -1248(%rbp), %xmm2
    addsd   -1080(%rbp), %xmm2
    mulsd   -1072(%rbp), %xmm2
    movsd   %xmm2, -1408(%rbp)   /* FR4 */

    mov     -1016(%rbp), %eax
    test    %eax, %eax
    jz      .Lriemann_hllc

    /* HLL branch */
    movsd   -1104(%rbp), %xmm0   /* SL */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lhll_left          /* SL > 0 */
    movsd   -1112(%rbp), %xmm0  /* SR */
    comisd  %xmm1, %xmm0
    jb      .Lhll_right         /* SR < 0 */

    /* middle case */
    mov     -1032(%rbp), %rdi
    xor     %r8d, %r8d
.Lhll_mid_loop:
    cmp     $5, %r8d
    jge     .Lriemann_ret
    mov     %r8d, %r9d
    lea     -1360(%rbp), %r10   /* FL base */
    lea     -1440(%rbp), %r11   /* FR base */
    movsd   -8(%r10, %r9, 8), %xmm2 /* dummy to force correct addressing below */
    /* Actually compute addresses properly: FL[v] at (-1360 + 8*v)? Let's recompute: FL0=-1360,FL1=-1352,.. so FL[v] = -1360+8v */
    mov     $-1360, %rax
    mov     %r9, %rcx
    imul    $8, %rcx, %rcx
    add     %rcx, %rax           /* offset for FL[v] */
    movsd   (%rbp, %rax), %xmm0  /* FL[v] */
    mov     $-1440, %rax
    add     %rcx, %rax
    movsd   (%rbp, %rax), %xmm1  /* FR[v] */
    movsd   -1112(%rbp), %xmm3   /* SR */
    movsd   %xmm3, %xmm4
    mulsd   %xmm0, %xmm4         /* SR*FL */
    movsd   -1104(%rbp), %xmm5   /* SL */
    movsd   %xmm5, %xmm6
    mulsd   %xmm1, %xmm6         /* SL*FR */
    subsd   %xmm6, %xmm4         /* SR*FL - SL*FR */
    mulsd   %xmm3, %xmm5         /* SR*SL */
    mov     $-1280, %rax
    add     %rcx, %rax
    movsd   (%rbp, %rax), %xmm6  /* UR[v] */
    mov     $-1200, %rax
    add     %rcx, %rax
    movsd   (%rbp, %rax), %xmm7  /* UL[v] */
    subsd   %xmm7, %xmm6         /* UR-UL */
    mulsd   %xmm5, %xmm6         /* SR*SL*(UR-UL) */
    addsd   %xmm6, %xmm4         /* numerator */
    movsd   -1112(%rbp), %xmm0
    movsd   -1104(%rbp), %xmm1
    subsd   %xmm1, %xmm0         /* SR - SL */
    divsd   %xmm0, %xmm4
    movsd   %xmm4, (%rdi, %rcx)
    inc     %r8d
    jmp     .Lhll_mid_loop

.Lhll_left:
    mov     -1032(%rbp), %rdi
    xor     %r8d, %r8d
.Lhll_left_loop:
    cmp     $5, %r8d
    jge     .Lriemann_ret
    mov     %r8d, %rcx
    imul    $8, %rcx, %rcx
    mov     $-1360, %rax
    add     %rcx, %rax
    movsd   (%rbp, %rax), %xmm0
    movsd   %xmm0, (%rdi, %rcx)
    inc     %r8d
    jmp     .Lhll_left_loop

.Lhll_right:
    mov     -1032(%rbp), %rdi
    xor     %r8d, %r8d
.Lhll_right_loop:
    cmp     $5, %r8d
    jge     .Lriemann_ret
    mov     %r8d, %rcx
    imul    $8, %rcx, %rcx
    mov     $-1440, %rax
    add     %rcx, %rax
    movsd   (%rbp, %rax), %xmm0
    movsd   %xmm0, (%rdi, %rcx)
    inc     %r8d
    jmp     .Lhll_right_loop

.Lriemann_hllc:
    /* if SL >= 0: F = FL */
    movsd   -1104(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      .Lhllc_slneg
    mov     -1032(%rbp), %rdi
    xor     %r8d, %r8d
.Lhllc_sl_loop:
    cmp     $5, %r8d
    jge     .Lriemann_ret
    mov     %r8d, %rcx
    imul    $8, %rcx, %rcx
    mov     $-1360, %rax
    add     %rcx, %rax
    movsd   (%rbp, %rax), %xmm0
    movsd   %xmm0, (%rdi, %rcx)
    inc     %r8d
    jmp     .Lhllc_sl_loop

.Lhllc_slneg:
    /* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL)) */
    movsd   -1112(%rbp), %xmm0   /* SR */
    subsd   -1072(%rbp), %xmm0   /* SR-uR */
    movsd   %xmm0, -1448(%rbp)   /* SR-uR temp */
    movsd   -1064(%rbp), %xmm1   /* rR */
    mulsd   -1072(%rbp), %xmm1   /* rR*uR */
    mulsd   %xmm0, %xmm1         /* rR*uR*(SR-uR) */
    movsd   %xmm1, -1456(%rbp)

    movsd   -1104(%rbp), %xmm0   /* SL */
    subsd   -1048(%rbp), %xmm0   /* SL-uL */
    movsd   %xmm0, -1464(%rbp)
    movsd   -1040(%rbp), %xmm1   /* rL */
    mulsd   -1048(%rbp), %xmm1   /* rL*uL */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -1472(%rbp)   /* rL*uL*(SL-uL) */

    movsd   -1456(%rbp), %xmm0
    subsd   -1472(%rbp), %xmm0
    addsd   -1056(%rbp), %xmm0   /* +pL */
    subsd   -1080(%rbp), %xmm0   /* -pR */
    movsd   %xmm0, -1480(%rbp)   /* numerator */

    movsd   -1064(%rbp), %xmm0   /* rR */
    mulsd   -1448(%rbp), %xmm0   /* rR*(SR-uR) */
    movsd   -1040(%rbp), %xmm1   /* rL */
    mulsd   -1464(%rbp), %xmm1   /* rL*(SL-uL) */
    subsd   %xmm1, %xmm0         /* denom */
    movsd   -1480(%rbp), %xmm1
    divsd   %xmm0, %xmm1         /* qs */
    movsd   %xmm1, -1488(%rbp)   /* qs */

    /* nL = SL-uL (already -1464), dL = SL - qs */
    movsd   -1104(%rbp), %xmm0
    subsd   -1488(%rbp), %xmm0
    movsd   %xmm0, -1496(%rbp)   /* dL */
    /* nR = SR-uR (already -1448), dR = SR - qs */
    movsd   -1112(%rbp), %xmm0
    subsd   -1488(%rbp), %xmm0
    movsd   %xmm0, -1504(%rbp)   /* dR */

    /* ps = rL*nL*(qs-uL) + pL */
    movsd   -1488(%rbp), %xmm0   /* qs */
    subsd   -1048(%rbp), %xmm0   /* qs-uL */
    movsd   -1040(%rbp), %xmm1   /* rL */
    mulsd   -1464(%rbp), %xmm1   /* rL*nL */
    mulsd   %xmm0, %xmm1
    addsd   -1056(%rbp), %xmm1   /* +pL */
    movsd   %xmm1, -1512(%rbp)   /* ps */

    movsd   -1488(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      .Lhllc_qsneg

    /* qs >= 0: S=SL, U=UL, FF=FL */
    movsd   -1104(%rbp), %xmm0
    movsd   %xmm0, -1520(%rbp)   /* S */
    /* US0 = UL0*nL/dL */
    movsd   -1200(%rbp), %xmm0   /* UL0 */
    mulsd   -1464(%rbp), %xmm0   /* *nL */
    divsd   -1496(%rbp), %xmm0   /* /dL */
    movsd   %xmm0, -1560(%rbp)   /* US0 */
    movsd   %xmm0, %xmm1
    mulsd   -1488(%rbp), %xmm1   /* *qs */
    movsd   %xmm1, -1552(%rbp)   /* US1 */
    movsd   -1184(%rbp), %xmm0   /* UL2 */
    mulsd   -1464(%rbp), %xmm0
    divsd   -1496(%rbp), %xmm0
    movsd   %xmm0, -1544(%rbp)   /* US2 */
    movsd   -1176(%rbp), %xmm0   /* UL3 */
    mulsd   -1464(%rbp), %xmm0
    divsd   -1496(%rbp), %xmm0
    movsd   %xmm0, -1536(%rbp)   /* US3 */
    movsd   -1168(%rbp), %xmm0   /* UL4 */
    mulsd   -1464(%rbp), %xmm0
    divsd   -1496(%rbp), %xmm0   /* UL4*nL/dL */
    movsd   -1512(%rbp), %xmm1   /* ps */
    mulsd   -1488(%rbp), %xmm1   /* ps*qs */
    movsd   -1056(%rbp), %xmm2   /* pL */
    mulsd   -1048(%rbp), %xmm2   /* pL*uL */
    subsd   %xmm2, %xmm1         /* ps*qs - pL*uL */
    divsd   -1496(%rbp), %xmm1   /* /dL */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1528(%rbp)   /* US4 */

    /* set U pointer = UL(-1200..), FF pointer = FL(-1360..) */
    mov     $-1200, %r12
    mov     $-1360, %r13
    jmp     .Lhllc_compute

.Lhllc_qsneg:
    movsd   -1112(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      .Lhllc_srneg

    /* SR >= 0: S=SR,U=UR,FF=FR */
    movsd   -1112(%rbp), %xmm0
    movsd   %xmm0, -1520(%rbp)
    movsd   -1280(%rbp), %xmm0   /* UR0 */
    mulsd   -1448(%rbp), %xmm0   /* *nR */
    divsd   -1504(%rbp), %xmm0   /* /dR */
    movsd   %xmm0, -1560(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   -1488(%rbp), %xmm1
    movsd   %xmm1, -1552(%rbp)
    movsd   -1264(%rbp), %xmm0   /* UR2 */
    mulsd   -1448(%rbp), %xmm0
    divsd   -1504(%rbp), %xmm0
    movsd   %xmm0, -1544(%rbp)
    movsd   -1256(%rbp), %xmm0   /* UR3 */
    mulsd   -1448(%rbp), %xmm0
    divsd   -1504(%rbp), %xmm0
    movsd   %xmm0, -1536(%rbp)
    movsd   -1248(%rbp), %xmm0   /* UR4 */
    mulsd   -1448(%rbp), %xmm0
    divsd   -1504(%rbp), %xmm0
    movsd   -1512(%rbp), %xmm1
    mulsd   -1488(%rbp), %xmm1
    movsd   -1080(%rbp), %xmm2   /* pR */
    mulsd   -1072(%rbp), %xmm2   /* pR*uR */
    subsd   %xmm2, %xmm1
    divsd   -1504(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1528(%rbp)

    mov     $-1280, %r12
    mov     $-1440, %r13
    jmp     .Lhllc_compute

.Lhllc_srneg:
    mov     -1032(%rbp), %rdi
    xor     %r8d, %r8d
.Lhllc_srneg_loop:
    cmp     $5, %r8d
    jge     .Lriemann_ret
    mov     %r8d, %rcx
    imul    $8, %rcx, %rcx
    mov     $-1440, %rax
    add     %rcx, %rax
    movsd   (%rbp, %rax), %xmm0
    movsd   %xmm0, (%rdi, %rcx)
    inc     %r8d
    jmp     .Lhllc_srneg_loop

.Lhllc_compute:
    /* F[v] = FF[v] + S*(US[v]-U[v]) for v=0..4 */
    mov     -1032(%rbp), %rdi
    xor     %r8d, %r8d
.Lhllc_compute_loop:
    cmp     $5, %r8d
    jge     .Lriemann_ret
    mov     %r8d, %rcx
    imul    $8, %rcx, %rcx
    /* US[v] at -1560+8v */
    mov     $-1560, %rax
    add     %rcx, %rax
    movsd   (%rbp, %rax), %xmm0   /* US[v] */
    mov     %r12, %rax
    add     %rcx, %rax
    movsd   (%rbp, %rax), %xmm1   /* U[v] */
    subsd   %xmm1, %xmm0          /* US-U */
    movsd   -1520(%rbp), %xmm2    /* S */
    mulsd   %xmm2, %xmm0
    mov     %r13, %rax
    add     %rcx, %rax
    movsd   (%rbp, %rax), %xmm1   /* FF[v] */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi, %rcx)
    inc     %r8d
    jmp     .Lhllc_compute_loop

.Lriemann_ret:
    ret

    .align 16
.Lsignmask:
    .quad 0x8000000000000000
    .quad 0
.Lfabsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0
.Leps99:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Linv01:
    .double 10.0
.Linv05:
    .double 2.0
.Lone:
    .double 1.0
.Ltwo:
    .double 2.0
.Lthree:
    .double 3.0
.Lfour:
    .double 4.0
.Lr1312:
    .double 1.0833333333333333
.Lquarter:
    .double 0.25
.Lem36:
    .double 1e-36
.Lp01:
    .double 0.1
.Lp06:
    .double 0.6
.Lp03:
    .double 0.3
.Lc26:
    .double 0.3333333333333333
.Cm76:
    .double -1.1666666666666667
.Lc116:
    .double 1.8333333333333333
.Cm16:
    .double -0.16666666666666666
.Lc56:
    .double 0.8333333333333333
.Lhalf:
    .double 0.5
