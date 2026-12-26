/* spark_faceflux.S
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux)
 *
 * SysV x86-64. Scalar implementation using SSE2.
 */
    .text
    .globl spark_faceflux
    .type spark_faceflux,@function

/* Stack layout for locals (all doubles, 8 bytes each unless noted):
 * We need per-call-to-faceloop temporary arrays:
 * flat[] for cells -1..n  => n+2 entries, double
 * right[] for cells -1..n, 7 doubles each => (n+2)*7 doubles
 * left[]  for cells -1..n, 7 doubles each => (n+2)*7 doubles
 *
 * We'll allocate on heap via... but we cannot call other functions (no malloc).
 * So use stack (alloca-style) via rsp adjustment. Sizes are runtime (n).
 */

/* Offsets of saved args on stack frame (we spill incoming args because
 * we use many registers across loops) */

/* Local stack frame (relative to rbp after setup):
 *  We'll build frame as:
 *   [rbp - 8]   : n
 *   [rbp - 16]  : q
 *   [rbp - 24]  : shock
 *   [rbp - 32]  : hybrid
 *   [rbp - 40]  : tiny
 *   [rbp - 48]  : smalldens
 *   [rbp - 56]  : smallpres
 *   [rbp - 64]  : cvisc
 *   [rbp - 72]  : flux
 *   [rbp - 80]  : flat_ptr
 *   [rbp - 88]  : right_ptr
 *   [rbp - 96]  : left_ptr
 *   [rbp - 104] : saved loop var c (long)
 *   [rbp - 112] : saved loop var f (long)
 *   [rbp - 120] : n_plus2 (long) count of cells -1..n
 * then dynamically sized arrays below that, 16-byte aligned.
 */

#define OFF_N        -8
#define OFF_Q        -16
#define OFF_SHOCK    -24
#define OFF_HYBRID   -32
#define OFF_TINY     -40
#define OFF_SMALLDENS -48
#define OFF_SMALLPRES -56
#define OFF_CVISC    -64
#define OFF_FLUX     -72
#define OFF_FLATPTR  -80
#define OFF_RIGHTPTR -88
#define OFF_LEFTPTR  -96
#define OFF_CVAR     -104
#define OFF_FVAR     -112
#define OFF_NCELLS   -120
#define OFF_TMP1     -128
#define OFF_TMP2     -136
#define OFF_TMP3     -144
#define OFF_TMP4     -152
#define OFF_TMP5     -160
#define OFF_TMP6     -168
#define OFF_TMP7     -176
#define OFF_TMP8     -184
#define FRAME_FIXED_SIZE 400

spark_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    /* save incoming args first (before messing with rsp) */
    /* args: rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens,
       xmm2=smallpres, xmm3=cvisc, r8=flux */
    push    %rdi
    push    %rsi
    push    %rdx
    push    %rcx
    push    %r8
    /* now allocate space for fixed locals + doubles for tiny etc */
    sub     $FRAME_FIXED_SIZE, %rsp

    mov     %rdi, OFF_N(%rbp)
    mov     %rsi, OFF_Q(%rbp)
    mov     %rdx, OFF_SHOCK(%rbp)
    mov     %rcx, OFF_HYBRID(%rbp)
    movsd   %xmm0, OFF_TINY(%rbp)
    movsd   %xmm1, OFF_SMALLDENS(%rbp)
    movsd   %xmm2, OFF_SMALLPRES(%rbp)
    movsd   %xmm3, OFF_CVISC(%rbp)
    mov     %r8, OFF_FLUX(%rbp)

    /* restore pushed regs no longer needed (we saved to frame slots above,
       but we pushed raw values earlier for arg-passing safety; pop them off
       since frame slots already hold the values) */
    add     $40, %rsp   /* undo the 5 pushes (we used frame slots instead) */

    /* n_cells = n + 2  (cells -1..n inclusive) */
    mov     OFF_N(%rbp), %rax
    add     $2, %rax
    mov     %rax, OFF_NCELLS(%rbp)

    /* allocate dynamic arrays on stack:
       flat: n_cells doubles
       right: n_cells*7 doubles
       left: n_cells*7 doubles
       total doubles = n_cells*15
       bytes = n_cells*15*8, round up to 16-byte alignment
    */
    mov     %rax, %rcx           /* n_cells */
    imul    $15, %rcx, %rcx
    imul    $8, %rcx, %rcx
    add     $31, %rcx
    and     $-16, %rcx
    sub     %rcx, %rsp
    mov     %rsp, %r9            /* base of dynamic area */

    /* flat_ptr = base */
    mov     %r9, OFF_FLATPTR(%rbp)
    /* right_ptr = base + n_cells*8 */
    mov     OFF_NCELLS(%rbp), %rax
    lea     (%r9, %rax, 8), %r10
    mov     %r10, OFF_RIGHTPTR(%rbp)
    /* left_ptr = right_ptr + n_cells*7*8 */
    mov     OFF_NCELLS(%rbp), %rax
    imul    $56, %rax, %rax
    add     %r10, %rax
    mov     %rax, OFF_LEFTPTR(%rbp)

    /* ============ STEP 1: compute flat[c] for c = -1 .. n ============ */
    mov     $-1, %rax
    mov     %rax, OFF_CVAR(%rbp)
flat_loop:
    mov     OFF_CVAR(%rbp), %rax
    mov     OFF_N(%rbp), %rcx
    cmp     %rcx, %rax
    jg      flat_loop_end

    /* m = 1.0 */
    movsd   .Lone(%rip), %xmm15   /* m accumulator */

    /* for j = c-1, c, c+1 */
    mov     %rax, %r8             /* j = c-1 */
    dec     %r8
    mov     $0, %r11              /* iteration counter 0,1,2 */
flat_j_loop:
    /* compute pointer for q cell j: idx = j+4; addr = q + idx*7*8 */
    mov     OFF_Q(%rbp), %r12
    lea     4(%r8), %r13
    imul    $56, %r13, %r14
    add     %r14, %r12            /* r12 = &q[cell j] */

    /* d1 = |p[j+1] - p[j-1]| ; p is field index 4 */
    /* cell j+1 */
    mov     %r12, %r13
    add     $56, %r13             /* cell j+1 base */
    movsd   32(%r13), %xmm0       /* p[j+1] */
    mov     %r12, %r14
    sub     $56, %r14             /* cell j-1 base */
    movsd   32(%r14), %xmm1       /* p[j-1] */
    subsd   %xmm1, %xmm0
    andpd   .Labsmask(%rip), %xmm0
    movsd   %xmm0, OFF_TMP1(%rbp)  /* d1 */

    /* d2 = |p[j+2] - p[j-2]| */
    mov     %r12, %r13
    add     $112, %r13
    movsd   32(%r13), %xmm0
    mov     %r12, %r14
    sub     $112, %r14
    movsd   32(%r14), %xmm1
    subsd   %xmm1, %xmm0
    andpd   .Labsmask(%rip), %xmm0
    movsd   %xmm0, OFF_TMP2(%rbp)  /* d2 */

    /* beta = d1 / max(d2, 1e-99) */
    movsd   OFF_TMP2(%rbp), %xmm1
    movsd   .Ltinyflat(%rip), %xmm2
    maxsd   %xmm2, %xmm1
    movsd   OFF_TMP1(%rbp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_TMP3(%rbp)  /* beta */

    /* z = d1 / (gamma[j]*p[j]) ; gamma idx 5, p idx 4, cell j */
    movsd   40(%r12), %xmm1        /* gamma[j] */
    movsd   32(%r12), %xmm2        /* p[j] */
    mulsd   %xmm2, %xmm1
    movsd   OFF_TMP1(%rbp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_TMP4(%rbp)  /* z */

    /* g = clamp((0.85 - beta)/(0.85-0.75), 0, 1) */
    movsd   .Lp85(%rip), %xmm0
    subsd   OFF_TMP3(%rbp), %xmm0
    movsd   .Linv10(%rip), %xmm1   /* 1/0.10 = 10.0 */
    mulsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   .Lone(%rip), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_TMP5(%rbp)  /* g */

    /* if u[j+1] < u[j-1] */
    mov     %r12, %r13
    add     $56, %r13
    movsd   8(%r13), %xmm0          /* u[j+1] */
    mov     %r12, %r14
    sub     $56, %r14
    movsd   8(%r14), %xmm1          /* u[j-1] */
    comisd  %xmm1, %xmm0
    jae     flat_skip_second

    /* g2 = clamp((0.75 - z)/(0.75-0.25), 0, 1); g = max(g, g2) */
    movsd   .Lp75(%rip), %xmm0
    subsd   OFF_TMP4(%rbp), %xmm0
    movsd   .Linv50(%rip), %xmm1   /* 1/0.5 = 2.0 */
    mulsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   .Lone(%rip), %xmm1
    minsd   %xmm1, %xmm0
    movsd   OFF_TMP5(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_TMP5(%rbp)
    jmp     flat_after_g2
flat_skip_second:
    /* g <- 1 */
    movsd   .Lone(%rip), %xmm0
    movsd   %xmm0, OFF_TMP5(%rbp)
flat_after_g2:

    movsd   OFF_TMP5(%rbp), %xmm0
    minsd   %xmm0, %xmm15          /* m = min(m, g) */

    inc     %r8
    inc     %r11
    cmp     $3, %r11
    jl      flat_j_loop

    /* store flat[c] */
    mov     OFF_FLATPTR(%rbp), %r9
    mov     OFF_CVAR(%rbp), %rax
    lea     1(%rax), %rcx          /* index = c - (-1) = c+1 */
    lea     (%r9, %rcx, 8), %r10
    movsd   %xmm15, (%r10)

    mov     OFF_CVAR(%rbp), %rax
    inc     %rax
    mov     %rax, OFF_CVAR(%rbp)
    jmp     flat_loop
flat_loop_end:

    /* ============ STEP 2: compute right[c], left[c] for c=-1..n ============ */
    mov     $-1, %rax
    mov     %rax, OFF_CVAR(%rbp)
face_loop:
    mov     OFF_CVAR(%rbp), %rax
    mov     OFF_N(%rbp), %rcx
    cmp     %rcx, %rax
    jg      face_loop_end

    /* load flat[c] into xmm14 (persist across k loop) */
    mov     OFF_FLATPTR(%rbp), %r9
    lea     1(%rax), %rcx
    lea     (%r9, %rcx, 8), %r10
    movsd   (%r10), %xmm14

    /* base pointer for cell c in q: idx = c+4 */
    mov     OFF_Q(%rbp), %r12
    lea     4(%rax), %r13
    imul    $56, %r13, %r14
    add     %r14, %r12             /* r12 = &q[cell c] */

    mov     $0, %r11               /* k = 0..6 */
k_loop:
    /* s0..s4 = field k of cells c-2..c+2 */
    mov     %r12, %r13
    sub     $112, %r13
    movsd   (%r13,%r11,8), %xmm0   /* s0 */
    mov     %r12, %r13
    sub     $56, %r13
    movsd   (%r13,%r11,8), %xmm1   /* s1 */
    movsd   (%r12,%r11,8), %xmm2   /* s2 */
    mov     %r12, %r13
    add     $56, %r13
    movsd   (%r13,%r11,8), %xmm3   /* s3 */
    mov     %r12, %r13
    add     $112, %r13
    movsd   (%r13,%r11,8), %xmm4   /* s4 */

    movsd   %xmm0, OFF_TMP1(%rbp)  /* s0 */
    movsd   %xmm1, OFF_TMP2(%rbp)  /* s1 */
    movsd   %xmm2, OFF_TMP3(%rbp)  /* s2 */
    movsd   %xmm3, OFF_TMP4(%rbp)  /* s3 */
    movsd   %xmm4, OFF_TMP5(%rbp)  /* s4 */

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6            /* 2*s1 */
    subsd   %xmm6, %xmm5            /* s0-2s1 */
    addsd   %xmm2, %xmm5            /* s0-2s1+s2 */
    mulsd   %xmm5, %xmm5            /* ^2 */
    movsd   .L13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5            /* term1 */

    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    movsd   .Lfour(%rip), %xmm8
    mulsd   %xmm8, %xmm7            /* 4*s1 */
    subsd   %xmm7, %xmm6            /* s0-4s1 */
    movsd   %xmm2, %xmm7
    movsd   .Lthree(%rip), %xmm8
    mulsd   %xmm8, %xmm7            /* 3*s2 */
    addsd   %xmm7, %xmm6            /* s0-4s1+3s2 */
    mulsd   %xmm6, %xmm6
    movsd   .Lquarter(%rip), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5            /* b1 */
    movsd   %xmm5, OFF_TMP6(%rbp)   /* b1 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .L13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5

    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   .Lquarter(%rip), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5             /* b2 */
    movsd   %xmm5, OFF_TMP7(%rbp)    /* b2 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .L13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5

    movsd   %xmm2, %xmm6
    movsd   .Lthree(%rip), %xmm8
    mulsd   %xmm8, %xmm6             /* 3*s2 */
    movsd   %xmm3, %xmm7
    movsd   .Lfour(%rip), %xmm8
    mulsd   %xmm8, %xmm7             /* 4*s3 */
    subsd   %xmm7, %xmm6             /* 3s2-4s3 */
    addsd   %xmm4, %xmm6             /* 3s2-4s3+s4 */
    mulsd   %xmm6, %xmm6
    movsd   .Lquarter(%rip), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5              /* b3 */
    movsd   %xmm5, OFF_TMP8(%rbp)     /* b3 */

    /* tau = |b1 - b3| */
    movsd   OFF_TMP6(%rbp), %xmm0
    movsd   OFF_TMP8(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    andpd   .Labsmask(%rip), %xmm0    /* tau in xmm0 */

    /* c1 = 1 + tau/(b1+eps), c2 = 1+tau/(b2+eps), c3=1+tau/(b3+eps) */
    movsd   .Leps36(%rip), %xmm9
    movsd   OFF_TMP6(%rbp), %xmm1
    addsd   %xmm9, %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   .Lone(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, OFF_TMP6(%rbp)     /* c1 */

    movsd   OFF_TMP7(%rbp), %xmm1
    addsd   %xmm9, %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   .Lone(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, OFF_TMP7(%rbp)     /* c2 */

    movsd   OFF_TMP8(%rbp), %xmm1
    addsd   %xmm9, %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   .Lone(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, OFF_TMP8(%rbp)     /* c3 */

    /* ---- right ---- d = (0.1, 0.6, 0.3) */
    movsd   .Ld1r(%rip), %xmm0
    mulsd   OFF_TMP6(%rbp), %xmm0     /* a1 = d1*c1 */
    movsd   .Ld2r(%rip), %xmm1
    mulsd   OFF_TMP7(%rbp), %xmm1     /* a2 */
    movsd   .Ld3r(%rip), %xmm2
    mulsd   OFF_TMP8(%rbp), %xmm2     /* a3 */

    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3               /* sum */
    movsd   %xmm0, %xmm4
    divsd   %xmm3, %xmm4                /* w1 */
    movsd   %xmm1, %xmm5
    divsd   %xmm3, %xmm5                /* w2 */
    movsd   %xmm2, %xmm6
    divsd   %xmm3, %xmm6                /* w3 */

    /* r = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6 */
    movsd   OFF_TMP1(%rbp), %xmm0      /* s0 */
    movsd   .Ltwo(%rip), %xmm7
    mulsd   %xmm7, %xmm0                /* 2s0 */
    movsd   OFF_TMP2(%rbp), %xmm1       /* s1 */
    movsd   .Lseven(%rip), %xmm7
    mulsd   %xmm7, %xmm1                /* 7s1 */
    subsd   %xmm1, %xmm0                /* 2s0-7s1 */
    movsd   OFF_TMP3(%rbp), %xmm1       /* s2 */
    movsd   .Leleven(%rip), %xmm7
    mulsd   %xmm7, %xmm1                /* 11s2 */
    addsd   %xmm1, %xmm0                /* 2s0-7s1+11s2 */
    movsd   .Lsixth(%rip), %xmm7
    mulsd   %xmm7, %xmm0
    mulsd   %xmm4, %xmm0                /* term1 */

    movsd   OFF_TMP2(%rbp), %xmm1       /* s1 */
    xorpd   .Lsignmask(%rip), %xmm1     /* -s1 */
    movsd   OFF_TMP3(%rbp), %xmm2       /* s2 */
    movsd   .Lfive(%rip), %xmm7
    mulsd   %xmm7, %xmm2                 /* 5s2 */
    addsd   %xmm2, %xmm1                 /* -s1+5s2 */
    movsd   OFF_TMP4(%rbp), %xmm2        /* s3 */
    movsd   .Ltwo(%rip), %xmm7
    mulsd   %xmm7, %xmm2                 /* 2s3 */
    addsd   %xmm2, %xmm1                 /* -s1+5s2+2s3 */
    movsd   .Lsixth(%rip), %xmm7
    mulsd   %xmm7, %xmm1
    mulsd   %xmm5, %xmm1                 /* term2 */
    addsd   %xmm1, %xmm0

    movsd   OFF_TMP3(%rbp), %xmm1        /* s2 */
    movsd   .Ltwo(%rip), %xmm7
    mulsd   %xmm7, %xmm1                  /* 2s2 */
    movsd   OFF_TMP4(%rbp), %xmm2         /* s3 */
    movsd   .Lfive(%rip), %xmm7
    mulsd   %xmm7, %xmm2                  /* 5s3 */
    addsd   %xmm2, %xmm1                  /* 2s2+5s3 */
    movsd   OFF_TMP5(%rbp), %xmm2         /* s4 */
    subsd   %xmm2, %xmm1                  /* 2s2+5s3-s4 */
    movsd   .Lsixth(%rip), %xmm7
    mulsd   %xmm7, %xmm1
    mulsd   %xmm6, %xmm1                  /* term3 */
    addsd   %xmm1, %xmm0                  /* r in xmm0 */
    movsd   %xmm0, OFF_TMP6(%rbp)         /* store r (reuse tmp6) */

    /* ---- left ---- d = (0.3, 0.6, 0.1) ; recompute c1,c2,c3 (overwritten).
       Need to redo since we destroyed tmp6/7/8 holding c-values. Recompute. */
    /* recompute b1,b2,b3 quickly using stored s-values (tmp1..5) */
    movsd   OFF_TMP1(%rbp), %xmm0
    movsd   OFF_TMP2(%rbp), %xmm1
    movsd   OFF_TMP3(%rbp), %xmm2
    movsd   OFF_TMP4(%rbp), %xmm3
    movsd   OFF_TMP5(%rbp), %xmm4

    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm9
    addsd   %xmm9, %xmm9
    subsd   %xmm9, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .L13_12(%rip), %xmm9
    mulsd   %xmm9, %xmm5
    movsd   %xmm0, %xmm9
    movsd   %xmm1, %xmm10
    movsd   .Lfour(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    subsd   %xmm10, %xmm9
    movsd   %xmm2, %xmm10
    movsd   .Lthree(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9
    mulsd   %xmm9, %xmm9
    movsd   .Lquarter(%rip), %xmm11
    mulsd   %xmm11, %xmm9
    addsd   %xmm9, %xmm5
    movsd   %xmm5, OFF_TMP7(%rbp)       /* b1 -> tmp7 */

    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm9
    subsd   %xmm9, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .L13_12(%rip), %xmm9
    mulsd   %xmm9, %xmm5
    movsd   %xmm1, %xmm9
    subsd   %xmm3, %xmm9
    mulsd   %xmm9, %xmm9
    movsd   .Lquarter(%rip), %xmm11
    mulsd   %xmm11, %xmm9
    addsd   %xmm9, %xmm5
    movsd   %xmm5, OFF_TMP8(%rbp)        /* b2 -> tmp8 */

    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm9
    subsd   %xmm9, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .L13_12(%rip), %xmm9
    mulsd   %xmm9, %xmm5
    movsd   %xmm2, %xmm9
    movsd   .Lthree(%rip), %xmm11
    mulsd   %xmm11, %xmm9
    movsd   %xmm3, %xmm10
    movsd   .Lfour(%rip), %xmm11
    mulsd   %xmm11, %xmm10
    subsd   %xmm10, %xmm9
    addsd   %xmm4, %xmm9
    mulsd   %xmm9, %xmm9
    movsd   .Lquarter(%rip), %xmm11
    mulsd   %xmm11, %xmm9
    addsd   %xmm9, %xmm5                 /* b3 */

    /* tau = |b1(tmp7) - b3| */
    movsd   OFF_TMP7(%rbp), %xmm0
    subsd   %xmm5, %xmm0
    andpd   .Labsmask(%rip), %xmm0        /* tau */

    movsd   .Leps36(%rip), %xmm9
    movsd   OFF_TMP7(%rbp), %xmm1
    addsd   %xmm9, %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   .Lone(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, OFF_TMP7(%rbp)         /* c1 */

    movsd   OFF_TMP8(%rbp), %xmm1
    addsd   %xmm9, %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   .Lone(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, OFF_TMP8(%rbp)         /* c2 */

    movsd   %xmm5, %xmm1                   /* b3 */
    addsd   %xmm9, %xmm1
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   .Lone(%rip), %xmm3
    addsd   %xmm3, %xmm2                   /* c3 in xmm2 */

    /* left weights: d = (0.3, 0.6, 0.1) */
    movsd   .Ld1l(%rip), %xmm0
    mulsd   OFF_TMP7(%rbp), %xmm0          /* a1 */
    movsd   .Ld2l(%rip), %xmm1
    mulsd   OFF_TMP8(%rbp), %xmm1          /* a2 */
    movsd   .Ld3l(%rip), %xmm3
    mulsd   %xmm2, %xmm3                    /* a3 */

    movsd   %xmm0, %xmm4
    addsd   %xmm1, %xmm4
    addsd   %xmm3, %xmm4                    /* sum */
    movsd   %xmm0, %xmm5
    divsd   %xmm4, %xmm5                    /* w1 */
    movsd   %xmm1, %xmm6
    divsd   %xmm4, %xmm6                    /* w2 */
    movsd   %xmm3, %xmm7
    divsd   %xmm4, %xmm7                    /* w3 */

    /* l = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6 */
    movsd   OFF_TMP1(%rbp), %xmm0           /* s0 */
    xorpd   .Lsignmask(%rip), %xmm0          /* -s0 */
    movsd   OFF_TMP2(%rbp), %xmm1            /* s1 */
    movsd   .Lfive(%rip), %xmm8
    mulsd   %xmm8, %xmm1                      /* 5s1 */
    addsd   %xmm1, %xmm0                      /* -s0+5s1 */
    movsd   OFF_TMP3(%rbp), %xmm1             /* s2 */
    movsd   .Ltwo(%rip), %xmm8
    mulsd   %xmm8, %xmm1                      /* 2s2 */
    addsd   %xmm1, %xmm0                      /* -s0+5s1+2s2 */
    movsd   .Lsixth(%rip), %xmm8
    mulsd   %xmm8, %xmm0
    mulsd   %xmm5, %xmm0                      /* term1 */

    movsd   OFF_TMP2(%rbp), %xmm1             /* s1 */
    movsd   .Ltwo(%rip), %xmm8
    mulsd   %xmm8, %xmm1                       /* 2s1 */
    movsd   OFF_TMP3(%rbp), %xmm2              /* s2 */
    movsd   .Lfive(%rip), %xmm8
    mulsd   %xmm8, %xmm2                       /* 5s2 */
    addsd   %xmm2, %xmm1                       /* 2s1+5s2 */
    movsd   OFF_TMP4(%rbp), %xmm2              /* s3 */
    subsd   %xmm2, %xmm1                       /* 2s1+5s2-s3 */
    movsd   .Lsixth(%rip), %xmm8
    mulsd   %xmm8, %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0

    movsd   OFF_TMP3(%rbp), %xmm1              /* s2 */
    movsd   .Leleven(%rip), %xmm8
    mulsd   %xmm8, %xmm1                        /* 11s2 */
    movsd   OFF_TMP4(%rbp), %xmm2               /* s3 */
    movsd   .Lseven(%rip), %xmm8
    mulsd   %xmm8, %xmm2                        /* 7s3 */
    subsd   %xmm2, %xmm1                        /* 11s2-7s3 */
    movsd   OFF_TMP5(%rbp), %xmm2               /* s4 */
    movsd   .Ltwo(%rip), %xmm8
    mulsd   %xmm8, %xmm2                        /* 2s4 */
    addsd   %xmm2, %xmm1                        /* 11s2-7s3+2s4 */
    movsd   .Lsixth(%rip), %xmm8
    mulsd   %xmm8, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0                        /* l in xmm0 */

    /* r is in OFF_TMP6; l in xmm0 */
    movsd   OFF_TMP6(%rbp), %xmm1              /* r */
    movsd   OFF_TMP3(%rbp), %xmm2               /* s2 */

    /* r <- flat*r + (1-flat)*s2 */
    movsd   %xmm14, %xmm3                        /* flat */
    movsd   %xmm1, %xmm4
    mulsd   %xmm3, %xmm4                         /* flat*r */
    movsd   .Lone(%rip), %xmm5
    subsd   %xmm3, %xmm5                          /* 1-flat */
    movsd   %xmm2, %xmm6
    mulsd   %xmm5, %xmm6                          /* (1-flat)*s2 */
    addsd   %xmm6, %xmm4                          /* new r */

    /* l <- flat*l + (1-flat)*s2 */
    movsd   %xmm0, %xmm6
    mulsd   %xmm3, %xmm6                          /* flat*l */
    movsd   %xmm2, %xmm7
    mulsd   %xmm5, %xmm7                          /* (1-flat)*s2 */
    addsd   %xmm7, %xmm6                          /* new l */

    /* if (r-s2)*(s2-l) <= 0: r=s2, l=s2 */
    movsd   %xmm4, %xmm8
    subsd   %xmm2, %xmm8                           /* r - s2 */
    movsd   %xmm2, %xmm9
    subsd   %xmm6, %xmm9                           /* s2 - l */
    mulsd   %xmm9, %xmm8
    xorpd   %xmm9, %xmm9
    comisd  %xmm9, %xmm8
    ja      k_store                                 /* > 0, keep r,l */
    movsd   %xmm2, %xmm4
    movsd   %xmm2, %xmm6
k_store:
    /* store right[c][k] = xmm4 ; left[c][k] = xmm6 */
    mov     OFF_RIGHTPTR(%rbp), %r9
    mov     OFF_CVAR(%rbp), %rax
    lea     1(%rax), %rcx
    imul    $56, %rcx, %rcx
    lea     (%r9, %rcx), %r10
    movsd   %xmm4, (%r10,%r11,8)

    mov     OFF_LEFTPTR(%rbp), %r9
    lea     (%r9, %rcx), %r10
    movsd   %xmm6, (%r10,%r11,8)

    inc     %r11
    cmp     $7, %r11
    jl      k_loop

    /* clamp rho (field0) and p (field4) in right[c] and left[c] */
    mov     OFF_RIGHTPTR(%rbp), %r9
    mov     OFF_CVAR(%rbp), %rax
    lea     1(%rax), %rcx
    imul    $56, %rcx, %rcx
    lea     (%r9, %rcx), %r10
    movsd   (%r10), %xmm0
    movsd   OFF_SMALLDENS(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10)
    movsd   32(%r10), %xmm0
    movsd   OFF_SMALLPRES(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r10)

    mov     OFF_LEFTPTR(%rbp), %r9
    lea     (%r9, %rcx), %r10
    movsd   (%r10), %xmm0
    movsd   OFF_SMALLDENS(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10)
    movsd   32(%r10), %xmm0
    movsd   OFF_SMALLPRES(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r10)

    mov     OFF_CVAR(%rbp), %rax
    inc     %rax
    mov     %rax, OFF_CVAR(%rbp)
    jmp     face_loop
face_loop_end:

    /* ============ STEP 3 & 4: Riemann flux + artificial viscosity ============ */
    mov     $0, %rax
    mov     %rax, OFF_FVAR(%rbp)
riemann_loop:
    mov     OFF_FVAR(%rbp), %rax
    mov     OFF_N(%rbp), %rcx
    cmp     %rcx, %rax
    jg      riemann_loop_end

    /* L = right[f-1], R = left[f] */
    mov     OFF_RIGHTPTR(%rbp), %r9
    lea     0(%rax), %rcx          /* index for cell f-1 is (f-1)-(-1) = f */
    imul    $56, %rcx, %rcx
    lea     (%r9, %rcx), %r12       /* r12 = &L */

    mov     OFF_LEFTPTR(%rbp), %r9
    lea     1(%rax), %rcx           /* index for cell f is f - (-1) = f+1 */
    imul    $56, %rcx, %rcx
    lea     (%r9, %rcx), %r13       /* r13 = &R */

    /* load L and R fields */
    movsd   (%r12), %xmm0          /* rhoL */
    movsd   8(%r12), %xmm1         /* uL */
    movsd   16(%r12), %xmm2        /* vL */
    movsd   24(%r12), %xmm3        /* wL */
    movsd   32(%r12), %xmm4        /* pL */
    movsd   40(%r12), %xmm5        /* gammaL */

    movsd   (%r13), %xmm6          /* rhoR */
    movsd   8(%r13), %xmm7         /* uR */
    movsd   16(%r13), %xmm8        /* vR */
    movsd   24(%r13), %xmm9        /* wR */
    movsd   32(%r13), %xmm10       /* pR */
    movsd   40(%r13), %xmm11       /* gammaR */

    /* store to tmp slots for convenience (we need many values persistently) */
    movsd   %xmm0, OFF_TMP1(%rbp)  /* rhoL */
    movsd   %xmm1, OFF_TMP2(%rbp)  /* uL */
    movsd   %xmm4, OFF_TMP3(%rbp)  /* pL */
    movsd   %xmm6, OFF_TMP4(%rbp)  /* rhoR */
    movsd   %xmm7, OFF_TMP5(%rbp)  /* uR */
    movsd   %xmm10, OFF_TMP6(%rbp) /* pR */

    /* check tiny condition: any of rhoL,rhoR,pL,pR >0 and < tiny */
    mov     $0, %r8                /* flag zero-flux */
    movsd   OFF_TINY(%rbp), %xmm12

    movsd   %xmm0, %xmm13
    xorpd   %xmm14, %xmm14
    comisd  %xmm14, %xmm13
    jbe     check2
    comisd  %xmm12, %xmm13
    jae     check2
    mov     $1, %r8
check2:
    movsd   %xmm6, %xmm13
    xorpd   %xmm14, %xmm14
    comisd  %xmm14, %xmm13
    jbe     check3
    comisd  %xmm12, %xmm13
    jae     check3
    mov     $1, %r8
check3:
    movsd   %xmm4, %xmm13
    xorpd   %xmm14, %xmm14
    comisd  %xmm14, %xmm13
    jbe     check4
    comisd  %xmm12, %xmm13
    jae     check4
    mov     $1, %r8
check4:
    movsd   %xmm10, %xmm13
    xorpd   %xmm14, %xmm14
    comisd  %xmm14, %xmm13
    jbe     checkdone
    comisd  %xmm12, %xmm13
    jae     checkdone
    mov     $1, %r8
checkdone:

    /* flux output pointer */
    mov     OFF_FLUX(%rbp), %r14
    mov     OFF_FVAR(%rbp), %rax
    imul    $40, %rax, %rax
    add     %rax, %r14              /* r14 = &flux[5*f] */

    cmp     $1, %r8
    jne     do_full_riemann

    /* zero flux */
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r14)
    movsd   %xmm0, 8(%r14)
    movsd   %xmm0, 16(%r14)
    movsd   %xmm0, 24(%r14)
    movsd   %xmm0, 32(%r14)
    jmp     riemann_visc

do_full_riemann:
    /* reload full L, R into named tmp slots (0..6 fields) using stack:
       Use TMP7/8 area cannot hold everything; instead reload directly
       from memory each time needed. */

    /* compute cL = sqrt(gammaL*pL/rhoL) */
    movsd   40(%r12), %xmm0        /* gammaL */
    movsd   32(%r12), %xmm1        /* pL */
    mulsd   %xmm1, %xmm0
    movsd   (%r12), %xmm1          /* rhoL */
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, OFF_TMP7(%rbp)  /* cL */

    movsd   40(%r13), %xmm0
    movsd   32(%r13), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   (%r13), %xmm1
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, OFF_TMP8(%rbp)   /* cR */

    /* SL = min(uL-cL, uR-cR) */
    movsd   8(%r12), %xmm0
    subsd   OFF_TMP7(%rbp), %xmm0    /* uL-cL */
    movsd   8(%r13), %xmm1
    subsd   OFF_TMP8(%rbp), %xmm1    /* uR-cR */
    minsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_TMP1(%rbp)    /* SL (reuse) */

    /* SR = max(uL+cL, uR+cR) */
    movsd   8(%r12), %xmm0
    addsd   OFF_TMP7(%rbp), %xmm0
    movsd   8(%r13), %xmm1
    addsd   OFF_TMP8(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_TMP2(%rbp)    /* SR */

    /* E_L, E_R; store at TMP3,TMP4 */
    movsd   8(%r12), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r12), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r12), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0               /* u^2+v^2+w^2 */
    movsd   .Lhalf(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   (%r12), %xmm1
    mulsd   %xmm1, %xmm0                /* 0.5*rho*(..) */
    movsd   48(%r12), %xmm1             /* reL */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_TMP3(%rbp)       /* E_L */

    movsd   8(%r13), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lhalf(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   (%r13), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   48(%r13), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_TMP4(%rbp)        /* E_R */

    /* decide branch: hybrid && (shock[f-1]!=0 || shock[f]!=0) */
    mov     OFF_HYBRID(%rbp), %rcx
    cmp     $0, %rcx
    je      not_hybrid_case
    mov     OFF_SHOCK(%rbp), %rdx
    mov     OFF_FVAR(%rbp), %rax
    /* shock index for cell i is shock[i+1]; cell f-1 -> index f ; cell f -> index f+1 */
    mov     (%rdx,%rax,8), %rsi       /* shock[f] = cell f-1 */
    lea     1(%rax), %rdi
    mov     (%rdx,%rdi,8), %rdi       /* shock[f+1] = cell f */
    or      %rdi, %rsi
    cmp     $0, %rsi
    jne     hybrid_branch
not_hybrid_case:
    jmp     non_hybrid_branch

hybrid_branch:
    /* F <- F_L if SL>0 ; F_R if SR<0; else HLL */
    movsd   OFF_TMP1(%rbp), %xmm0      /* SL */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      use_FL
    movsd   OFF_TMP2(%rbp), %xmm0      /* SR */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      use_FR
    jmp     use_HLL

use_FL:
    call_computeF_L_inline:
    /* compute F_L and store to flux */
    movsd   (%r12), %xmm0              /* rhoL */
    movsd   8(%r12), %xmm1              /* uL */
    movsd   16(%r12), %xmm2             /* vL */
    movsd   24(%r12), %xmm3             /* wL */
    movsd   32(%r12), %xmm4             /* pL */
    movsd   OFF_TMP3(%rbp), %xmm5       /* E_L */

    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6                 /* rho*u */
    movsd   %xmm6, (%r14)                /* F0 */

    movsd   %xmm6, %xmm7
    mulsd   %xmm1, %xmm7                 /* rho*u*u */
    addsd   %xmm4, %xmm7
    movsd   %xmm7, 8(%r14)               /* F1 */

    movsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, 16(%r14)

    movsd   %xmm6, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, 24(%r14)

    movsd   %xmm5, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, 32(%r14)
    jmp     riemann_visc

use_FR:
    movsd   (%r13), %xmm0
    movsd   8(%r13), %xmm1
    movsd   16(%r13), %xmm2
    movsd   24(%r13), %xmm3
    movsd   32(%r13), %xmm4
    movsd   OFF_TMP4(%rbp), %xmm5

    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, (%r14)

    movsd   %xmm6, %xmm7
    mulsd   %xmm1, %xmm7
    addsd   %xmm4, %xmm7
    movsd   %xmm7, 8(%r14)

    movsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, 16(%r14)

    movsd   %xmm6, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, 24(%r14)

    movsd   %xmm5, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, 32(%r14)
    jmp     riemann_visc

use_HLL:
    /* F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
    movsd   OFF_TMP1(%rbp), %xmm15      /* SL */
    movsd   OFF_TMP2(%rbp), %xmm14      /* SR */

    /* compute F_L components into stack temp area using TMP5..  We'll use
       a small local buffer at [rsp] area; but rsp changed. Use dedicated
       extra stack slots appended earlier? We'll just use registers/mem via
       r15 pointer into unused dynamic region end (safe scratch): use
       the flux-local buffer right after current frame using sub rsp.
       Simplify: compute component-by-component directly.
    */
    mov     $0, %r15                     /* component index 0..4 */
hll_comp_loop:
    /* Load L values */
    movsd   (%r12), %xmm0               /* rhoL */
    movsd   8(%r12), %xmm1               /* uL */
    movsd   16(%r12), %xmm2              /* vL */
    movsd   24(%r12), %xmm3              /* wL */
    movsd   32(%r12), %xmm4              /* pL */
    movsd   OFF_TMP3(%rbp), %xmm5        /* E_L */

    movsd   (%r13), %xmm6                /* rhoR */
    movsd   8(%r13), %xmm7               /* uR */
    movsd   16(%r13), %xmm8               /* vR */
    movsd   24(%r13), %xmm9               /* wR */
    movsd   32(%r13), %xmm10              /* pR */
    movsd   OFF_TMP4(%rbp), %xmm11        /* E_R */

    cmp     $0, %r15
    jne     hll_c1
    /* component 0: F0=rho*u ; U0=rho */
    movsd   %xmm0, %xmm12
    mulsd   %xmm1, %xmm12                 /* FL0 */
    movsd   %xmm6, %xmm13
    mulsd   %xmm7, %xmm13                 /* FR0 */
    movsd   %xmm0, %xmm0                  /* UL0=rhoL already in xmm0 */
    movsd   %xmm6, %xmm6                  /* UR0=rhoR already in xmm6 */
    jmp     hll_combine
hll_c1:
    cmp     $1, %r15
    jne     hll_c2
    /* component1: F1 = rho*u*u+p ; U1 = rho*u */
    movsd   %xmm0, %xmm12
    mulsd   %xmm1, %xmm12
    mulsd   %xmm1, %xmm12
    addsd   %xmm4, %xmm12
    movsd   %xmm6, %xmm13
    mulsd   %xmm7, %xmm13
    mulsd   %xmm7, %xmm13
    addsd   %xmm10, %xmm13
    movsd   %xmm0, %xmm0
    mulsd   %xmm1, %xmm0                   /* UL1 */
    movsd   %xmm6, %xmm6
    mulsd   %xmm7, %xmm6                   /* UR1 */
    jmp     hll_combine
hll_c2:
    cmp     $2, %r15
    jne     hll_c3
    /* component2: F2=rho*u*v ; U2=rho*v */
    movsd   %xmm0, %xmm12
    mulsd   %xmm1, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   %xmm6, %xmm13
    mulsd   %xmm7, %xmm13
    mulsd   %xmm8, %xmm13
    movsd   %xmm0, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm6, %xmm6
    mulsd   %xmm8, %xmm6
    jmp     hll_combine
hll_c3:
    cmp     $3, %r15
    jne     hll_c4
    /* component3: F3=rho*u*w ; U3=rho*w */
    movsd   %xmm0, %xmm12
    mulsd   %xmm1, %xmm12
    mulsd   %xmm3, %xmm12
    movsd   %xmm6, %xmm13
    mulsd   %xmm7, %xmm13
    mulsd   %xmm9, %xmm13
    movsd   %xmm0, %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm6, %xmm6
    mulsd   %xmm9, %xmm6
    jmp     hll_combine
hll_c4:
    /* component4: F4=(E+p)*u ; U4=E */
    movsd   %xmm5, %xmm12
    addsd   %xmm4, %xmm12
    mulsd   %xmm1, %xmm12
    movsd   %xmm11, %xmm13
    addsd   %xmm10, %xmm13
    mulsd   %xmm7, %xmm13
    movsd   %xmm5, %xmm0                  /* UL4 */
    movsd   %xmm11, %xmm6                 /* UR4 */

hll_combine:
    /* xmm12=FL, xmm13=FR, xmm0=UL, xmm6=UR */
    movsd   %xmm14, %xmm1                  /* SR */
    mulsd   %xmm12, %xmm1                  /* SR*FL */
    movsd   %xmm15, %xmm2                  /* SL */
    mulsd   %xmm13, %xmm2                  /* SL*FR */
    subsd   %xmm2, %xmm1                   /* SR*FL - SL*FR */

    movsd   %xmm6, %xmm3
    subsd   %xmm0, %xmm3                   /* UR-UL */
    movsd   %xmm14, %xmm4
    mulsd   %xmm15, %xmm4                   /* SR*SL */
    mulsd   %xmm3, %xmm4                     /* SR*SL*(UR-UL) */
    addsd   %xmm4, %xmm1

    movsd   %xmm14, %xmm5
    subsd   %xmm15, %xmm5                    /* SR - SL */
    divsd   %xmm5, %xmm1

    mov     %r15, %rax
    imul    $8, %rax, %rax
    movsd   %xmm1, (%r14,%rax)

    inc     %r15
    cmp     $5, %r15
    jl      hll_comp_loop
    jmp     riemann_visc

non_hybrid_branch:
    movsd   OFF_TMP1(%rbp), %xmm0          /* SL */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     use_FL                          /* SL>=0 -> F_L */

    /* compute qs */
    movsd   OFF_TMP2(%rbp), %xmm10          /* SR */
    movsd   (%r13), %xmm0                   /* rhoR */
    movsd   8(%r13), %xmm1                  /* uR */
    movsd   %xmm10, %xmm2
    subsd   %xmm1, %xmm2                     /* SR-uR */
    movsd   %xmm0, %xmm3
    mulsd   %xmm1, %xmm3
    mulsd   %xmm2, %xmm3                     /* rhoR*uR*(SR-uR) */

    movsd   OFF_TMP1(%rbp), %xmm11           /* SL */
    movsd   (%r12), %xmm4                    /* rhoL */
    movsd   8(%r12), %xmm5                   /* uL */
    movsd   %xmm11, %xmm6
    subsd   %xmm5, %xmm6                      /* SL-uL */
    movsd   %xmm4, %xmm7
    mulsd   %xmm5, %xmm7
    mulsd   %xmm6, %xmm7                      /* rhoL*uL*(SL-uL) */

    subsd   %xmm7, %xmm3                      /* numerator part */
    movsd   32(%r12), %xmm8                   /* pL */
    addsd   %xmm8, %xmm3
    movsd   32(%r13), %xmm9                   /* pR */
    subsd   %xmm9, %xmm3                      /* numerator */

    movsd   %xmm0, %xmm12
    mulsd   %xmm2, %xmm12                     /* rhoR*(SR-uR) */
    movsd   %xmm4, %xmm13
    mulsd   %xmm6, %xmm13                     /* rhoL*(SL-uL) */
    subsd   %xmm13, %xmm12                    /* denom */

    movsd   %xmm3, %xmm14
    divsd   %xmm12, %xmm14                    /* qs */
    movsd   %xmm14, OFF_TMP7(%rbp)            /* qs */

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movsd   %xmm14, %xmm0
    subsd   %xmm5, %xmm0                       /* qs - uL */
    movsd   %xmm4, %xmm1
    mulsd   %xmm6, %xmm1                        /* rhoL*(SL-uL) */
    mulsd   %xmm0, %xmm1
    addsd   %xmm8, %xmm1                         /* ps */
    movsd   %xmm1, OFF_TMP8(%rbp)                /* ps */

    movsd   OFF_TMP7(%rbp), %xmm0                /* qs */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     star_use_L

    movsd   OFF_TMP2(%rbp), %xmm0                /* SR */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     star_use_R
    jmp     use_FR

star_use_L:
    /* K = L, S = SL */
    movsd   (%r12), %xmm0                        /* rhoK */
    movsd   8(%r12), %xmm1                        /* uK */
    movsd   16(%r12), %xmm2                        /* vK */
    movsd   24(%r12), %xmm3                        /* wK */
    movsd   32(%r12), %xmm4                        /* pK */
    movsd   OFF_TMP3(%rbp), %xmm5                  /* E_K */
    movsd   OFF_TMP1(%rbp), %xmm6                  /* S = SL */
    jmp     star_compute

star_use_R:
    movsd   (%r13), %xmm0
    movsd   8(%r13), %xmm1
    movsd   16(%r13), %xmm2
    movsd   24(%r13), %xmm3
    movsd   32(%r13), %xmm4
    movsd   OFF_TMP4(%rbp), %xmm5
    movsd   OFF_TMP2(%rbp), %xmm6                   /* S = SR */

star_compute:
    /* d = S - qs */
    movsd   %xmm6, %xmm7
    subsd   OFF_TMP7(%rbp), %xmm7                    /* d */
    movsd   %xmm7, OFF_TMP5(%rbp)                     /* save d */

    /* S - uK */
    movsd   %xmm6, %xmm8
    subsd   %xmm1, %xmm8                               /* S - uK */

    /* fac = rhoK*(S-uK)/d */
    movsd   %xmm0, %xmm9
    mulsd   %xmm8, %xmm9
    divsd   %xmm7, %xmm9                               /* fac = rhoK*(S-uK)/d = Us0 */
    movsd   %xmm9, OFF_TMP6(%rbp)                       /* Us0 */

    movsd   OFF_TMP7(%rbp), %xmm10                       /* qs */
    movsd   %xmm9, %xmm11
    mulsd   %xmm10, %xmm11                               /* Us1 = Us0*qs */

    movsd   %xmm9, %xmm12
    mulsd   %xmm2, %xmm12                                 /* Us2 = Us0*vK ... wait need rho*v*(S-uK)/d */
    /* Actually Us2 formula: rho_K*v_K*(S-uK)/d = v_K * Us0 */
    /* xmm12 currently = Us0 * vK -> correct */

    movsd   %xmm9, %xmm13
    mulsd   %xmm3, %xmm13                                  /* Us3 = Us0*wK */

    /* Us4 = EK*(S-uK)/d + (ps*qs - pK*uK)/d */
    movsd   %xmm5, %xmm14
    mulsd   %xmm8, %xmm14
    divsd   %xmm7, %xmm14                                   /* EK*(S-uK)/d */
    movsd   OFF_TMP8(%rbp), %xmm15                          /* ps */
    mulsd   %xmm10, %xmm15                                   /* ps*qs */
    movsd   %xmm4, %xmm0
    mulsd   %xmm1, %xmm0                                      /* pK*uK */
    subsd   %xmm0, %xmm15                                     /* ps*qs - pK*uK */
    divsd   %xmm7, %xmm15                                     /* /d */
    addsd   %xmm15, %xmm14                                     /* Us4 */

    /* now compute F_K components and U_K, then F = F_K + S*(Us - U_K) */
    /* reload K values fresh (xmm regs got clobbered) */
    /* We used star branch target to know which side; redo load based on qs sign checked above.
       To know which side again, check qs sign (stable, deterministic) */
    movsd   OFF_TMP7(%rbp), %xmm1                 /* qs */
    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm1
    jae     star_reload_L
star_reload_R:
    movsd   (%r13), %xmm0
    movsd   8(%r13), %xmm1
    movsd   16(%r13), %xmm2
    movsd   24(%r13), %xmm3
    movsd   32(%r13), %xmm4
    movsd   OFF_TMP4(%rbp), %xmm5
    movsd   OFF_TMP2(%rbp), %xmm6
    jmp     star_reload_done
star_reload_L:
    movsd   (%r12), %xmm0
    movsd   8(%r12), %xmm1
    movsd   16(%r12), %xmm2
    movsd   24(%r12), %xmm3
    movsd   32(%r12), %xmm4
    movsd   OFF_TMP3(%rbp), %xmm5
    movsd   OFF_TMP1(%rbp), %xmm6
star_reload_done:
    /* xmm0=rhoK,1=uK,2=vK,3=wK,4=pK,5=EK,6=S */

    /* FK0 = rhoK*uK ; UK0=rhoK */
    movsd   %xmm0, %xmm7
    mulsd   %xmm1, %xmm7                           /* FK0 */
    movsd   %xmm6, %xmm8
    mulsd   OFF_TMP6(%rbp), %xmm9                  /* dummy, not used */
    /* Us0 saved at TMP6 */
    movsd   OFF_TMP6(%rbp), %xmm9                  /* Us0 */
    movsd   %xmm9, %xmm10
    subsd   %xmm0, %xmm10                           /* Us0 - UK0 */
    mulsd   %xmm6, %xmm10                            /* S*(Us0-UK0) */
    addsd   %xmm10, %xmm7                             /* F0 */
    movsd   %xmm7, (%r14)

    /* component1: FK1=rhoK*uK*uK+pK ; UK1=rhoK*uK ; Us1 = Us0*qs */
    movsd   %xmm0, %xmm7
    mulsd   %xmm1, %xmm7
    mulsd   %xmm1, %xmm7
    addsd   %xmm4, %xmm7                             /* FK1 */
    movsd   %xmm0, %xmm8
    mulsd   %xmm1, %xmm8                              /* UK1 */
    movsd   OFF_TMP6(%rbp), %xmm9                     /* Us0 */
    mulsd   OFF_TMP7(%rbp), %xmm9                      /* Us1 = Us0*qs */
    movsd   %xmm9, %xmm10
    subsd   %xmm8, %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm7
    movsd   %xmm7, 8(%r14)

    /* component2: FK2 = rhoK*uK*vK ; UK2 = rhoK*vK ; Us2 = Us0*vK */
    movsd   %xmm0, %xmm7
    mulsd   %xmm1, %xmm7
    mulsd   %xmm2, %xmm7                               /* FK2 */
    movsd   %xmm0, %xmm8
    mulsd   %xmm2, %xmm8                                /* UK2 */
    movsd   OFF_TMP6(%rbp), %xmm9
    mulsd   %xmm2, %xmm9                                 /* Us2 */
    movsd   %xmm9, %xmm10
    subsd   %xmm8, %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm7
    movsd   %xmm7, 16(%r14)

    /* component3: FK3 = rhoK*uK*wK ; UK3=rhoK*wK ; Us3=Us0*wK */
    movsd   %xmm0, %xmm7
    mulsd   %xmm1, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm0, %xmm8
    mulsd   %xmm3, %xmm8
    movsd   OFF_TMP6(%rbp), %xmm9
    mulsd   %xmm3, %xmm9
    movsd   %xmm9, %xmm10
    subsd   %xmm8, %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm7
    movsd   %xmm7, 24(%r14)

    /* component4: FK4=(EK+pK)*uK ; UK4=EK ; Us4 computed earlier in xmm14 before reload (lost!) 
       Need recompute Us4 now since regs got clobbered. */
    movsd   %xmm6, OFF_TMP2(%rbp)        /* save S temporarily (reuse tmp2, SR no longer needed on this path) */
    /* recompute (S-uK) and d from stored qs and known uK(xmm1), pK(xmm4), EK(xmm5), ps(TMP8) */
    movsd   OFF_TMP2(%rbp), %xmm9        /* S */
    subsd   %xmm1, %xmm9                  /* S - uK */
    movsd   %xmm9, %xmm10
    movsd   OFF_TMP5(%rbp), %xmm11        /* d */
    movsd   %xmm5, %xmm12
    mulsd   %xmm10, %xmm12
    divsd   %xmm11, %xmm12                 /* EK*(S-uK)/d */
    movsd   OFF_TMP8(%rbp), %xmm13         /* ps */
    mulsd   OFF_TMP7(%rbp), %xmm13          /* ps*qs */
    movsd   %xmm4, %xmm14
    mulsd   %xmm1, %xmm14                   /* pK*uK */
    subsd   %xmm14, %xmm13                   /* ps*qs - pK*uK */
    divsd   %xmm11, %xmm13                    /* /d */
    addsd   %xmm13, %xmm12                     /* Us4 */

    movsd   %xmm4, %xmm7
    addsd   %xmm5, %xmm7                        /* pK + EK  ... need (EK+pK)*uK */
    mulsd   %xmm1, %xmm7                         /* FK4 */
    movsd   %xmm12, %xmm8
    subsd   %xmm5, %xmm8                          /* Us4 - UK4(=EK) */
    mulsd   OFF_TMP2(%rbp), %xmm8                  /* S*(Us4-UK4) */
    addsd   %xmm8, %xmm7
    movsd   %xmm7, 32(%r14)
    jmp     riemann_visc

riemann_visc:
    /* artificial viscosity: A = cell f-1, B = cell f of q */
    mov     OFF_Q(%rbp), %r12
    mov     OFF_FVAR(%rbp), %rax
    /* cell f-1 idx = f-1+4 = f+3 */
    lea     3(%rax), %rcx
    imul    $56, %rcx, %rcx
    lea     (%r12,%rcx), %r13          /* &A */
    /* cell f idx = f+4 */
    lea     4(%rax), %rcx
    imul    $56, %rcx, %rcx
    lea     (%r12,%rcx), %r15          /* &B */

    movsd   8(%r13), %xmm0              /* uA */
    movsd   8(%r15), %xmm1              /* uB */
    movsd   %xmm1, %xmm2
    subsd   %xmm0, %xmm2                 /* uB-uA */
    xorpd   .Lsignmask(%rip), %xmm2       /* -(uB-uA) */
    xorpd   %xmm3, %xmm3
    maxsd   %xmm3, %xmm2                  /* max(-(uB-uA),0) */
    movsd   OFF_CVISC(%rbp), %xmm4
    mulsd   %xmm4, %xmm2                   /* nu */

    /* C_A components */
    movsd   (%r13), %xmm5                  /* rhoA */
    movsd   8(%r13), %xmm6                  /* uA */
    movsd   16(%r13), %xmm7                  /* vA */
    movsd   24(%r13), %xmm8                   /* wA */
    movsd   48(%r13), %xmm9                    /* reA */

    movsd   %xmm5, %xmm10
    mulsd   %xmm6, %xmm10                       /* CA1 = rhoA*uA */
    movsd   %xmm5, %xmm11
    mulsd   %xmm7, %xmm11                        /* CA2 */
    movsd   %xmm5, %xmm12
    mulsd   %xmm8, %xmm12                         /* CA3 */

    movsd   %xmm6, %xmm13
    mulsd   %xmm6, %xmm13
    movsd   %xmm7, %xmm14
    mulsd   %xmm7, %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm8, %xmm14
    mulsd   %xmm8, %xmm14
    addsd   %xmm14, %xmm13                         /* u^2+v^2+w^2 */
    movsd   .Lhalf(%rip), %xmm14
    mulsd   %xmm14, %xmm13
    mulsd   %xmm5, %xmm13
    addsd   %xmm9, %xmm13                           /* CA4 */

    /* C_B */
    movsd   (%r15), %xmm0                         /* rhoB */
    movsd   8(%r15), %xmm1                         /* uB */
    movsd   16(%r15), %xmm3                         /* vB */
    movsd   24(%r15), %xmm4                          /* wB */
    movsd   48(%r15), %xmm5                           /* reB */

    movsd   %xmm0, %xmm6
    /* CB0 = rhoB */
    movsd   %xmm0, %xmm7
    mulsd   %xmm1, %xmm7                               /* CB1 */
    movsd   %xmm0, %xmm8
    mulsd   %xmm3, %xmm8                                /* CB2 */
    movsd   %xmm0, %xmm9
    mulsd   %xmm4, %xmm9                                 /* CB3 */

    movsd   %xmm1, %xmm14
    mulsd   %xmm1, %xmm14
    movsd   %xmm3, %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm4, %xmm15
    mulsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm14
    movsd   .Lhalf(%rip), %xmm15
    mulsd   %xmm15, %xmm14
    mulsd   %xmm0, %xmm14
    addsd   %xmm5, %xmm14                                 /* CB4 */

    /* diff0 = rhoA - rhoB */
    movsd   (%r13), %xmm15
    subsd   %xmm0, %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm15                                 /* placeholder not used */
    /* recompute properly: nu*(CA - CB) added to flux */

    movsd   (%r13), %xmm15
    subsd   %xmm0, %xmm15                                  /* CA0 - CB0 = rhoA-rhoB */
    mulsd   %xmm2, %xmm15
    movsd   (%r14), %xmm0
    addsd   %xmm15, %xmm0
    movsd   %xmm0, (%r14)

    movsd   %xmm10, %xmm15
    subsd   %xmm7, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   8(%r14), %xmm0
    addsd   %xmm15, %xmm0
    movsd   %xmm0, 8(%r14)

    movsd   %xmm11, %xmm15
    subsd   %xmm8, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   16(%r14), %xmm0
    addsd   %xmm15, %xmm0
    movsd   %xmm0, 16(%r14)

    movsd   %xmm12, %xmm15
    subsd   %xmm9, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   24(%r14), %xmm0
    addsd   %xmm15, %xmm0
    movsd   %xmm0, 24(%r14)

    movsd   %xmm13, %xmm15
    subsd   %xmm14, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   32(%r14), %xmm0
    addsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r14)

    mov     OFF_FVAR(%rbp), %rax
    inc     %rax
    mov     %rax, OFF_FVAR(%rbp)
    jmp     riemann_loop
riemann_loop_end:

    leave
    ret

    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .align 16
.Lone:        .double 1.0
.Lhalf:       .double 0.5
.Ltwo:        .double 2.0
.Lthree:      .double 3.0
.Lfour:       .double 4.0
.Lfive:       .double 5.0
.Lseven:      .double 7.0
.Leleven:     .double 11.0
.Lsixth:      .double 0.16666666666666666
.L13_12:      .double 1.0833333333333333
.Lquarter:    .double 0.25
.Leps36:      .double 1e-36
.Ltinyflat:   .double 1e-99
.Lp85:        .double 0.85
.Lp75:        .double 0.75
.Linv10:      .double 10.0
.Linv50:      .double 2.0
.Ld1r:        .double 0.1
.Ld2r:        .double 0.6
.Ld3r:        .double 0.3
.Ld1l:        .double 0.3
.Ld2l:        .double 0.6
.Ld3l:        .double 0.1
    .align 16
.Labsmask:    .quad 0x7fffffffffffffff
              .quad 0x7fffffffffffffff
    .align 16
.Lsignmask:   .quad 0x8000000000000000
              .quad 0x8000000000000000
