/* ni_faceflux - x86-64 SysV, AT&T syntax
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 */

    .text
    .globl ni_faceflux
    .type ni_faceflux,@function

/*
 * Stack layout (allocated once at entry), all under rbp-relative frame:
 *   We use a dedicated stack frame pointer r15save area... Actually we use rbp
 *   as frame base after saving original rbp, so:
 *
 *   [rbp_frame + 0]   tiny
 *   [rbp_frame + 8]   smalldens
 *   [rbp_frame + 16]  smallpres
 *   [rbp_frame + 24]  cvisc
 *   [rbp_frame + 32]  shock pointer saved copy
 *   [rbp_frame + 40]  flat array base  (m doubles)
 *   ... left array (m*7 doubles) after flat
 *   ... right array (m*7 doubles) after left
 *
 * Registers used across the whole function body:
 *   rbx = n
 *   r12 = q
 *   r13 = flux
 *   r14 = hybrid
 *   rbp = frame base pointer (our scratch data block, NOT classic frame pointer)
 *   r9  = flat_base
 *   r10 = left_base
 *   r11 = right_base
 *
 * shock pointer is kept in memory at [rbp+32] since we need many scratch regs
 * elsewhere and don't want to dedicate a callee-saved register to it.
 */

ni_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %rbx      /* n */
    movq    %rsi, %r12      /* q */
    movq    %rdx, %r15      /* shock (temp, will store to memory) */
    movq    %rcx, %r14      /* hybrid */
    movq    %r8,  %r13      /* flux */

    /* m = n+2 */
    lea     2(%rbx), %rax
    movq    %rax, %r15b_placeholder_unused  /* no-op removed below */

    /* compute total bytes: 40 (scalars+shockptr) + m*8 + m*56 + m*56 = 40 + m*120 */
    lea     2(%rbx), %rax      /* m */
    imul    $120, %rax, %rcx
    add     $40, %rcx
    add     $15, %rcx
    and     $-16, %rcx
    sub     %rcx, %rsp
    movq    %rsp, %rbp         /* frame base */

    movsd   %xmm0, 0(%rbp)     /* tiny */
    movsd   %xmm1, 8(%rbp)     /* smalldens */
    movsd   %xmm2, 16(%rbp)    /* smallpres */
    movsd   %xmm3, 24(%rbp)    /* cvisc */
    movq    %r15, 32(%rbp)     /* shock pointer */

    lea     40(%rbp), %r9      /* flat_base */
    lea     2(%rbx), %rax      /* m */
    shl     $3, %rax
    lea     (%r9,%rax), %r10   /* left_base */
    lea     2(%rbx), %rax
    imul    $56, %rax, %rax
    lea     (%r10,%rax), %r11  /* right_base */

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

    movsd   -24(%rdx), %xmm2    /* p[c-1] */
    movsd   88(%rdx), %xmm3     /* p[c+1] */
    movapd  %xmm3, %xmm4
    subsd   %xmm2, %xmm4
    andpd   .Labsmask(%rip), %xmm4    /* d1 */

    movsd   -80(%rdx), %xmm5    /* p[c-2] */
    movsd   144(%rdx), %xmm6    /* p[c+2] */
    movapd  %xmm6, %xmm7
    subsd   %xmm5, %xmm7
    andpd   .Labsmask(%rip), %xmm7    /* d2 */

    movsd   .Ltiny99(%rip), %xmm8
    maxsd   %xmm8, %xmm7              /* max(d2,1e-99) */
    movapd  %xmm4, %xmm8
    divsd   %xmm7, %xmm8              /* b */

    mulsd   %xmm0, %xmm1               /* gamma*p */
    movapd  %xmm4, %xmm2
    divsd   %xmm1, %xmm2               /* z */

    movsd   .Lc085(%rip), %xmm3
    subsd   %xmm8, %xmm3                /* 0.85-b */
    divsd   .Lc010(%rip), %xmm3
    minsd   .Lone(%rip), %xmm3
    xorpd   %xmm9, %xmm9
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
    movapd  %xmm7, %xmm6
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
    imul    $7, %rax, %r8        /* idx*7 */

    mov     $0, %rdx              /* k = 0 */

.Lk_loop:
    cmp     $7, %rdx
    jge     .Lk_done

    /* pointer to s0: cell (c-2) -> q index (c-2+3)=c+1, *56 bytes, plus k*8 */
    lea     1(%rcx), %rax
    imul    $56, %rax, %rax
    lea     (%r12,%rax), %rsi
    lea     (%rsi,%rdx,8), %rsi      /* pointer to s0 (reuse rsi) */

    movsd   0(%rsi), %xmm0         /* s0 */
    movsd   56(%rsi), %xmm1        /* s1 */
    movsd   112(%rsi), %xmm2       /* s2 */
    movsd   168(%rsi), %xmm3       /* s3 */
    movsd   224(%rsi), %xmm4       /* s4 */

    /* R1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movapd  %xmm0, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm1, %xmm6
    mulsd   .Lc7(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .Lc11(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lc6(%rip), %xmm5       /* R1 */

    /* R2 = (-s1 + 5*s2 + 2*s3)/6 */
    movapd  %xmm1, %xmm6
    xorpd   .Lsignmask(%rip), %xmm6
    movapd  %xmm2, %xmm7
    mulsd   .Lc5(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm3, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    divsd   .Lc6(%rip), %xmm6       /* R2 */

    /* R3 = (2*s2 + 5*s3 - s4)/6 */
    movapd  %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    movapd  %xmm3, %xmm8
    mulsd   .Lc5(%rip), %xmm8
    addsd   %xmm8, %xmm7
    subsd   %xmm4, %xmm7
    divsd   .Lc6(%rip), %xmm7       /* R3 */

    /* L1 = (-s0 + 5*s1 + 2*s2)/6 */
    movapd  %xmm0, %xmm8
    xorpd   .Lsignmask(%rip), %xmm8
    movapd  %xmm1, %xmm9
    mulsd   .Lc5(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movapd  %xmm2, %xmm9
    addsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm8
    divsd   .Lc6(%rip), %xmm8       /* L1 */

    /* L2 = (2*s1 + 5*s2 - s3)/6 */
    movapd  %xmm1, %xmm9
    addsd   %xmm9, %xmm9
    movapd  %xmm2, %xmm10
    mulsd   .Lc5(%rip), %xmm10
    addsd   %xmm10, %xmm9
    subsd   %xmm3, %xmm9
    divsd   .Lc6(%rip), %xmm9       /* L2 */

    /* L3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movapd  %xmm2, %xmm10
    mulsd   .Lc11(%rip), %xmm10
    movapd  %xmm3, %xmm11
    mulsd   .Lc7(%rip), %xmm11
    subsd   %xmm11, %xmm10
    movapd  %xmm4, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm10
    divsd   .Lc6(%rip), %xmm10      /* L3 */

    /* spill R1,R2,R3,L1,L2,L3 (48 bytes) */
    sub     $48, %rsp
    movsd   %xmm5, 0(%rsp)
    movsd   %xmm6, 8(%rsp)
    movsd   %xmm7, 16(%rsp)
    movsd   %xmm8, 24(%rsp)
    movsd   %xmm9, 32(%rsp)
    movsd   %xmm10, 40(%rsp)

    /* b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2 */
    movapd  %xmm0, %xmm5
    movapd  %xmm1, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc1312(%rip), %xmm5

    movapd  %xmm0, %xmm6
    movapd  %xmm1, %xmm7
    mulsd   .Lc4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movapd  %xmm2, %xmm7
    mulsd   .Lc3(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5             /* b1 */
    movapd  %xmm5, %xmm11            /* b1 */

    /* b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2 */
    movapd  %xmm1, %xmm5
    movapd  %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc1312(%rip), %xmm5

    movapd  %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5              /* b2 */
    movapd  %xmm5, %xmm12             /* b2 */

    /* b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2 */
    movapd  %xmm2, %xmm5
    movapd  %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc1312(%rip), %xmm5

    movapd  %xmm2, %xmm6
    mulsd   .Lc3(%rip), %xmm6
    movapd  %xmm3, %xmm7
    mulsd   .Lc4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5               /* b3 */
    movapd  %xmm5, %xmm13              /* b3 */

    /* tau = |b1-b3| */
    movapd  %xmm11, %xmm14
    subsd   %xmm13, %xmm14
    andpd   .Labsmask(%rip), %xmm14    /* tau */

    /* c1,c2,c3 */
    movsd   .Lc1em36(%rip), %xmm5
    movapd  %xmm11, %xmm6
    addsd   %xmm5, %xmm6
    movapd  %xmm14, %xmm0
    divsd   %xmm6, %xmm0
    addsd   .Lone(%rip), %xmm0          /* c1 */

    movsd   .Lc1em36(%rip), %xmm5
    movapd  %xmm12, %xmm6
    addsd   %xmm5, %xmm6
    movapd  %xmm14, %xmm1
    divsd   %xmm6, %xmm1
    addsd   .Lone(%rip), %xmm1          /* c2 */

    movsd   .Lc1em36(%rip), %xmm5
    movapd  %xmm13, %xmm6
    addsd   %xmm5, %xmm6
    movapd  %xmm14, %xmm2
    divsd   %xmm6, %xmm2
    addsd   .Lone(%rip), %xmm2          /* c3 */

    /* right weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3 */
    movapd  %xmm0, %xmm3
    mulsd   .Lc01(%rip), %xmm3
    movapd  %xmm1, %xmm4
    mulsd   .Lc06(%rip), %xmm4
    movapd  %xmm2, %xmm5
    mulsd   .Lc03(%rip), %xmm5
    movapd  %xmm3, %xmm6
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
    movapd  %xmm0, %xmm3
    mulsd   .Lc03(%rip), %xmm3
    movapd  %xmm1, %xmm4
    mulsd   .Lc06(%rip), %xmm4
    movapd  %xmm2, %xmm5
    mulsd   .Lc01(%rip), %xmm5
    movapd  %xmm3, %xmm6
    addsd   %xmm4, %xmm6
    addsd   %xmm5, %xmm6
    divsd   %xmm6, %xmm3
    divsd   %xmm6, %xmm4
    divsd   %xmm6, %xmm5
    movsd   40(%rsp), %xmm7           /* L1 (16+24) */
    mulsd   %xmm3, %xmm7
    movsd   48(%rsp), %xmm8           /* L2 (16+32) */
    mulsd   %xmm4, %xmm8
    addsd   %xmm8, %xmm7
    movsd   56(%rsp), %xmm9           /* L3 (16+40) */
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
    lea     (%r12,%rax), %rsi
    movsd   112(%rsi,%rdx,8), %xmm5          /* s2 */

    movapd  %xmm7, %xmm8                   /* l */
    mulsd   %xmm3, %xmm8
    movapd  %xmm5, %xmm9
    mulsd   %xmm4, %xmm9
    addsd   %xmm9, %xmm8                   /* l_blend */

    movapd  %xmm6, %xmm9                   /* r */
    mulsd   %xmm3, %xmm9
    movapd  %xmm5, %xmm10
    mulsd   %xmm4, %xmm10
    addsd   %xmm10, %xmm9                  /* r_blend */

    /* if (r-s2)*(s2-l) <= 0: l=s2, r=s2 */
    movapd  %xmm9, %xmm10
    subsd   %xmm5, %xmm10                   /* r-s2 */
    movapd  %xmm5, %xmm11
    subsd   %xmm8, %xmm11                   /* s2-l */
    mulsd   %xmm11, %xmm10                  /* product */
    xorpd   %xmm12, %xmm12
    comisd  %xmm12, %xmm10
    ja      .Lkeep_lr
    movapd  %xmm5, %xmm8
    movapd  %xmm5, %xmm9
.Lkeep_lr:

    /* store left[idx*7+k] = l_blend(xmm8), right[idx*7+k] = r_blend(xmm9) */
    lea     (%r8,%rdx), %rax               /* idx*7 + k */
    movsd   %xmm8, (%r10,%rax,8)
    movsd   %xmm9, (%r11,%rax,8)

    inc     %rdx
    jmp     .Lk_loop
.Lk_done:

    /* clamp rho and p for left[c] and right[c] */
    /* left rho */
    movsd   (%r10,%r8,8), %xmm0
    movsd   8(%rbp), %xmm1                 /* smalldens */
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10,%r8,8)

    movsd   32(%r10,%r8,8), %xmm0          /* left p (k=4) */
    movsd   16(%rbp), %xmm1                /* smallpres */
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r10,%r8,8)

    movsd   (%r11,%r8,8), %xmm0            /* right rho */
    movsd   8(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%r8,8)

    movsd   32(%r11,%r8,8), %xmm0          /* right p */
    movsd   16(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r11,%r8,8)

    inc     %rcx
    jmp     .Lface_loop
.Lface_done:

    /* ===================== PASS 3+4: Riemann flux + viscosity ===================== */
    mov     $0, %rcx              /* face f */
.Lflux_loop:
    cmp     %rbx, %rcx
    jg      .Lflux_done

    /* L = right[idx=f] (cell f-1), R = left[idx=f+1] (cell f) */
    mov     %rcx, %rax
    imul    $7, %rax, %rax
    lea     (%r11,%rax,8), %rsi    /* &right[f-1][0] */

    lea     1(%rcx), %rax
    imul    $7, %rax, %rax
    lea     (%r10,%rax,8), %rdi    /* &left[f][0] */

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
    movapd  %xmm0, %xmm14
    minsd   %xmm7, %xmm14
    minsd   %xmm4, %xmm14
    minsd   %xmm11, %xmm14

    /* output location */
    mov     %rcx, %r8
    imul    $5, %r8, %r8
    lea     (%r13,%r8,8), %r8        /* flux[f] base */

    movsd   0(%rbp), %xmm15          /* tiny */
    comisd  %xmm15, %xmm14
    jae     .Lflux_compute

    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r8)
    movsd   %xmm0, 8(%r8)
    movsd   %xmm0, 16(%r8)
    movsd   %xmm0, 24(%r8)
    movsd   %xmm0, 32(%r8)
    jmp     .Lflux_visc

.Lflux_compute:
    /* cL = sqrt(gammaL*pL/rhoL) */
    movapd  %xmm5, %xmm15
    mulsd   %xmm4, %xmm15
    divsd   %xmm0, %xmm15
    sqrtsd  %xmm15, %xmm15            /* cL */

    sub     $320, %rsp
    /* layout within this 320-byte block:
       0   rhoL   8  uL    16 vL   24 wL   32 pL   40 gammaL 48 reL  56 cL
       64  rhoR   72 uR    80 vR   88 wR   96 pR   104 gammaR 112 reR 120 cR
       128 SL     136 SR
       144 UL0..UL4 (144..183)
       184 FL0..FL4 (184..223)
       224 UR0..UR4 (224..263)
       264 FR0..FR4 (264..303)
    */
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    movsd   %xmm4, 32(%rsp)
    movsd   %xmm5, 40(%rsp)
    movsd   %xmm6, 48(%rsp)
    movsd   %xmm15, 56(%rsp)           /* cL */

    movapd  %xmm12, %xmm14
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
    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2                  /* uL-cL */
    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3                  /* uL+cL */

    movsd   72(%rsp), %xmm4               /* uR */
    movsd   120(%rsp), %xmm5              /* cR */
    movapd  %xmm4, %xmm6
    subsd   %xmm5, %xmm6                  /* uR-cR */
    movapd  %xmm4, %xmm7
    addsd   %xmm5, %xmm7                  /* uR+cR */

    movapd  %xmm2, %xmm8
    minsd   %xmm6, %xmm8                  /* SL */
    movapd  %xmm3, %xmm9
    maxsd   %xmm7, %xmm9                  /* SR */
    movsd   %xmm8, 128(%rsp)
    movsd   %xmm9, 136(%rsp)

    /* Build UL,FL */
    movsd   0(%rsp), %xmm0        /* rhoL */
    movsd   8(%rsp), %xmm1        /* uL */
    movsd   16(%rsp), %xmm2       /* vL */
    movsd   24(%rsp), %xmm3       /* wL */
    movsd   32(%rsp), %xmm4       /* pL */
    movsd   48(%rsp), %xmm5       /* reL */

    movsd   %xmm0, 144(%rsp)                 /* UL0 */
    movapd  %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 152(%rsp)                 /* UL1 */
    movapd  %xmm0, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, 160(%rsp)                 /* UL2 */
    movapd  %xmm0, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, 168(%rsp)                 /* UL3 */
    movapd  %xmm1, %xmm6
    mulsd   %xmm1, %xmm6
    movapd  %xmm2, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm3, %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   .Lhalf(%rip), %xmm6
    mulsd   %xmm0, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, 176(%rsp)                 /* UL4 */

    movsd   144(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 184(%rsp)                 /* FL0 */
    movsd   152(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, 192(%rsp)                 /* FL1 */
    movsd   160(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 200(%rsp)                 /* FL2 */
    movsd   168(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 208(%rsp)                 /* FL3 */
    movsd   176(%rsp), %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 216(%rsp)                 /* FL4 */

    /* Build UR,FR */
    movsd   64(%rsp), %xmm0        /* rhoR */
    movsd   72(%rsp), %xmm1        /* uR */
    movsd   80(%rsp), %xmm2        /* vR */
    movsd   88(%rsp), %xmm3        /* wR */
    movsd   96(%rsp), %xmm4        /* pR */
    movsd   112(%rsp), %xmm5       /* reR */

    movsd   %xmm0, 224(%rsp)                /* UR0 */
    movapd  %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 232(%rsp)                /* UR1 */
    movapd  %xmm0, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, 240(%rsp)                /* UR2 */
    movapd  %xmm0, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, 248(%rsp)                /* UR3 */
    movapd  %xmm1, %xmm6
    mulsd   %xmm1, %xmm6
    movapd  %xmm2, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm3, %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   .Lhalf(%rip), %xmm6
    mulsd   %xmm0, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, 256(%rsp)                /* UR4 */

    movsd   224(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 264(%rsp)                /* FR0 */
    movsd   232(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, 272(%rsp)                /* FR1 */
    movsd   240(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 280(%rsp)                /* FR2 */
    movsd   248(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 288(%rsp)                /* FR3 */
    movsd   256(%rsp), %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 296(%rsp)                /* FR4 */

    movsd   128(%rsp), %xmm0       /* SL */
    movsd   136(%rsp), %xmm1       /* SR */

    /* check hybrid/shock condition */
    cmp     $0, %r14
    je      .Lcheck_simple
    movq    32(%rbp), %r9              /* shock pointer */
    mov     (%r9,%rcx,8), %rax         /* shock[f] = cell f-1 */
    lea     1(%rcx), %rdx
    mov     (%r9,%rdx,8), %rdx         /* shock[f+1] = cell f */
    or      %rdx, %rax
    jz      .Lcheck_simple

    /* HLL (hybrid) branch */
    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm0
    ja      .Luse_FL_hll
    xorpd   %xmm2, %xmm2
    comisd  %xmm1, %xmm2
    ja      .Luse_FR_hll
    /* F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movapd  %xmm1, %xmm2
    subsd   %xmm0, %xmm2                   /* SR-SL */
    mov     $0, %edx
.Lhll_comp:
    movsd   184(%rsp,%rdx,1), %xmm3          /* FL[i] */
    mulsd   %xmm1, %xmm3                     /* SR*FL */
    movsd   264(%rsp,%rdx,1), %xmm4          /* FR[i] */
    mulsd   %xmm0, %xmm4                      /* SL*FR */
    subsd   %xmm4, %xmm3
    movsd   224(%rsp,%rdx,1), %xmm5           /* UR[i] */
    subsd   144(%rsp,%rdx,1), %xmm5            /* UR-UL */
    movapd  %xmm1, %xmm6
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
    movsd   184(%rsp,%rdx,1), %xmm3
    movsd   %xmm3, (%r8,%rdx,1)
    add     $8, %rdx
    cmp     $40, %rdx
    jl      .Lcopy_fl1
    jmp     .Lflux_visc

.Luse_FR_hll:
    mov     $0, %edx
.Lcopy_fr1:
    movsd   264(%rsp,%rdx,1), %xmm3
    movsd   %xmm3, (%r8,%rdx,1)
    add     $8, %rdx
    cmp     $40, %rdx
    jl      .Lcopy_fr1
    jmp     .Lflux_visc

.Lcheck_simple:
    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm0
    jb      .Lnot_SLge0
    mov     $0, %edx
.Lcopy_fl2:
    movsd   184(%rsp,%rdx,1), %xmm3
    movsd   %xmm3, (%r8,%rdx,1)
    add     $8, %rdx
    cmp     $40, %rdx
    jl      .Lcopy_fl2
    jmp     .Lflux_visc

.Lnot_SLge0:
    xorpd   %xmm2, %xmm2
    comisd  %xmm1, %xmm2
    jbe     .Lstar_region
    mov     $0, %edx
.Lcopy_fr2:
    movsd   264(%rsp,%rdx,1), %xmm3
    movsd   %xmm3, (%r8,%rdx,1)
    add     $8, %rdx
    cmp     $40, %rdx
    jl      .Lcopy_fr2
    jmp     .Lflux_visc

.Lstar_region:
    /* lm = rhoL*(SL-uL); rm = rhoR*(SR-uR) */
    movsd   0(%rsp), %xmm2          /* rhoL */
    movsd   8(%rsp), %xmm3          /* uL */
    movapd  %xmm0, %xmm4
    subsd   %xmm3, %xmm4                     /* SL-uL */
    mulsd   %xmm2, %xmm4                      /* lm */

    movsd   64(%rsp), %xmm5          /* rhoR */
    movsd   72(%rsp), %xmm6          /* uR */
    movapd  %xmm1, %xmm7
    subsd   %xmm6, %xmm7                      /* SR-uR */
    mulsd   %xmm5, %xmm7                       /* rm */

    /* qs = (rm*uR - lm*uL + pL - pR)/(rm-lm) */
    movsd   32(%rsp), %xmm8           /* pL */
    movsd   96(%rsp), %xmm9           /* pR */
    movapd  %xmm7, %xmm10
    mulsd   %xmm6, %xmm10                      /* rm*uR */
    movapd  %xmm4, %xmm11
    mulsd   %xmm3, %xmm11                       /* lm*uL */
    subsd   %xmm11, %xmm10
    addsd   %xmm8, %xmm10
    subsd   %xmm9, %xmm10                       /* numerator */
    movapd  %xmm7, %xmm12
    subsd   %xmm4, %xmm12                        /* rm-lm */
    movapd  %xmm10, %xmm13
    divsd   %xmm12, %xmm13                        /* qs */

    /* ps = lm*(qs-uL)+pL */
    movapd  %xmm13, %xmm14
    subsd   %xmm3, %xmm14
    mulsd   %xmm4, %xmm14
    addsd   %xmm8, %xmm14                          /* ps */

    /* save qs, ps to stack (we have plenty of room beyond 304) */
    movsd   %xmm13, 304(%rsp)       /* qs */
    movsd   %xmm14, 312(%rsp)       /* ps */

    xorpd   %xmm15, %xmm15
    comisd  %xmm15, %xmm13
    jb      .Lstar_right

    /* K = L, S = SL */
    movsd   0(%rsp), %xmm2    /* rhoK */
    movsd   8(%rsp), %xmm3    /* uK */
    movapd  %xmm0, %xmm5                /* S = SL */
    lea     144(%rsp), %rax             /* UK base */
    lea     184(%rsp), %rdx              /* FK base */
    movsd   32(%rsp), %xmm0              /* pK (reuse xmm0, SL no longer needed on this path) */
    jmp     .Lstar_common

.Lstar_right:
    movsd   64(%rsp), %xmm2    /* rhoK */
    movsd   72(%rsp), %xmm3    /* uK */
    movapd  %xmm1, %xmm5                 /* S = SR */
    lea     224(%rsp), %rax               /* UK base */
    lea     264(%rsp), %rdx              /* FK base */
    movsd   96(%rsp), %xmm0               /* pK */

.Lstar_common:
    /* xmm0 = pK now; reload qs/ps from stack */
    movsd   304(%rsp), %xmm13      /* qs */
    movsd   312(%rsp), %xmm14      /* ps */

    /* nk = S-uK; dk = S-qs */
    movapd  %xmm5, %xmm6
    subsd   %xmm3, %xmm6                   /* nk */
    movapd  %xmm5, %xmm7
    subsd   %xmm13, %xmm7                   /* dk */

    /* Us0 = rhoK*nk/dk */
    movapd  %xmm2, %xmm8
    mulsd   %xmm6, %xmm8
    divsd   %xmm7, %xmm8                     /* Us0 */
    /* Us1 = Us0*qs */
    movapd  %xmm8, %xmm9
    mulsd   %xmm13, %xmm9                     /* Us1 */
    /* Us2 = UK[2]*nk/dk ; Us3 = UK[3]*nk/dk */
    movsd   16(%rax), %xmm10
    mulsd   %xmm6, %xmm10
    divsd   %xmm7, %xmm10                      /* Us2 */
    movsd   24(%rax), %xmm11
    mulsd   %xmm6, %xmm11
    divsd   %xmm7, %xmm11                      /* Us3 */
    /* Us4 = (UK4*nk + ps*qs - pK*uK)/dk */
    movsd   32(%rax), %xmm12                   /* UK4 */
    mulsd   %xmm6, %xmm12                       /* UK4*nk */
    movapd  %xmm14, %xmm15                       /* ps */
    mulsd   %xmm13, %xmm15                        /* ps*qs */
    addsd   %xmm15, %xmm12
    mulsd   %xmm3, %xmm0                          /* pK*uK */
    subsd   %xmm0, %xmm12
    divsd   %xmm7, %xmm12                          /* Us4 */

    /* F = FK + S*(Us - UK), componentwise for all 5 */
    movsd   (%rax), %xmm1                          /* UK0 */
    movapd  %xmm8, %xmm4
    subsd   %xmm1, %xmm4                            /* Us0-UK0 */
    mulsd   %xmm5, %xmm4
    movsd   (%rdx), %xmm0                           /* FK0 */
    addsd   %xmm0, %xmm4
    movsd   %xmm4, (%r8)

    movsd   8(%rax), %xmm1                          /* UK1 */
    movapd  %xmm9, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm5, %xmm4
    movsd   8(%rdx), %xmm0
    addsd   %xmm0, %xmm4
    movsd   %xmm4, 8(%r8)

    movsd   16(%rax), %xmm1                         /* UK2 */
    movapd  %xmm10, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm5, %xmm4
    movsd   16(%rdx), %xmm0
    addsd   %xmm0, %xmm4
    movsd   %xmm4, 16(%r8)

    movsd   24(%rax), %xmm1                          /* UK3 */
    movapd  %xmm11, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm5, %xmm4
    movsd   24(%rdx), %xmm0
    addsd   %xmm0, %xmm4
    movsd   %xmm4, 24(%r8)

    movsd   32(%rax), %xmm1                           /* UK4 */
    movapd  %xmm12, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm5, %xmm4
    movsd   32(%rdx), %xmm0
    addsd   %xmm0, %xmm4
    movsd   %xmm4, 32(%r8)

.Lflux_visc:
    add     $320, %rsp

    /* artificial viscosity */
    movsd   24(%rbp), %xmm0           /* cvisc */
    xorpd   %xmm1, %xmm1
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
    movapd  %xmm2, %xmm4
    subsd   %xmm3, %xmm4                /* uA-uB */
    xorpd   %xmm5, %xmm5
    maxsd   %xmm5, %xmm4                 /* max(.,0) */
    mulsd   %xmm0, %xmm4                  /* nu */

    movsd   0(%rsi), %xmm6               /* rhoA */
    movsd   16(%rsi), %xmm7              /* vA */
    movsd   24(%rsi), %xmm8              /* wA */
    movsd   48(%rsi), %xmm9              /* reA */

    movsd   0(%rdi), %xmm10              /* rhoB */
    movsd   16(%rdi), %xmm11             /* vB */
    movsd   24(%rdi), %xmm12             /* wB */
    movsd   48(%rdi), %xmm13             /* reB */

    sub     $80, %rsp
    movsd   %xmm6, 0(%rsp)                  /* CA0 */
    movapd  %xmm6, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   %xmm15, 8(%rsp)                 /* CA1 */
    movapd  %xmm6, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, 16(%rsp)               /* CA2 */
    movapd  %xmm6, %xmm0
    mulsd   %xmm8, %xmm0
    movsd   %xmm0, 24(%rsp)               /* CA3 */
    movapd  %xmm2, %xmm0
    mulsd   %xmm2, %xmm0
    movapd  %xmm7, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm8, %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm9, %xmm0
    movsd   %xmm0, 32(%rsp)               /* CA4 */

    movsd   %xmm10, 40(%rsp)              /* CB0 */
    movapd  %xmm10, %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, 48(%rsp)               /* CB1 */
    movapd  %xmm10, %xmm0
    mulsd   %xmm11, %xmm0
    movsd   %xmm0, 56(%rsp)               /* CB2 */
    movapd  %xmm10, %xmm0
    mulsd   %xmm12, %xmm0
    movsd   %xmm0, 64(%rsp)               /* CB3 */
    movapd  %xmm3, %xmm0
    mulsd   %xmm3, %xmm0
    movapd  %xmm11, %xmm1
    mulsd   %xmm11, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm12, %xmm1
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
    lea     2(%rbx), %rax      /* m */
    imul    $120, %rax, %rcx
    add     $40, %rcx
    add     $15, %rcx
    and     $-16, %rcx
    add     %rcx, %rsp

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
