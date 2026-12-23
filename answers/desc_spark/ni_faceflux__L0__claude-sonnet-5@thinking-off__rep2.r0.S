/* ni_faceflux - x86-64 SysV AT&T GNU as implementation */
.text
.globl ni_faceflux
.type ni_faceflux,@function

/* Offsets of fields within a 7-double cell record */
#define DENS 0
#define VELX 1
#define VELY 2
#define VELZ 3
#define PRES 4
#define GAMC 5
#define RHOE 6

/*
 Stack frame layout (relative to rbp, rbp = rsp after sub, 16-aligned):
  We keep arguments in callee-saved registers:
    rbx = n
    r12 = q pointer (points to cell -3's record start, i.e. the raw pointer)
    r13 = shock pointer
    r14 = hybrid (as 64-bit, but we just need zero/nonzero)
    r15 = flux pointer
  xmm-ish constants: tiny, smalldens, smallpres, cvisc held on stack (doubles)
  Local arrays on stack:
    prevp[7] doubles
    qm[7] doubles
    qp[7] doubles
    a[7] doubles (temp copy region not needed - we index q directly)
    ua[5], ub[5], us[5], ul[5], ur[5], fl[5], fr[5] doubles for riemann
    L[7], R[7] for riemann call args (we just use prevp and qm directly as L,R)
  c loop variable kept in a stack slot (long)
*/

#define FRAME_SIZE 512

/* stack offsets (from rsp, after allocating FRAME_SIZE, 16-byte aligned) */
#define OFF_TINY       0
#define OFF_SMALLDENS  8
#define OFF_SMALLPRES  16
#define OFF_CVISC      24
#define OFF_PREVP      32      /* 7 doubles = 56 bytes */
#define OFF_QM         (OFF_PREVP+56)   /* 7 doubles */
#define OFF_QP         (OFF_QM+56)      /* 7 doubles */
#define OFF_UL         (OFF_QP+56)      /* 5 doubles */
#define OFF_UR         (OFF_UL+40)
#define OFF_FL         (OFF_UR+40)
#define OFF_FR         (OFF_FL+40)
#define OFF_US         (OFF_FR+40)
#define OFF_UA         (OFF_US+40)
#define OFF_UB         (OFF_UA+40)
#define OFF_F          (OFF_UB+40)      /* 5 doubles, local F accumulate */
#define OFF_C          (OFF_F+40)       /* long c */
#define OFF_N          (OFF_C+8)
/* total used so far must be < FRAME_SIZE */

ni_faceflux:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    /* save xmm args (tiny, smalldens, smallpres, cvisc) which come in xmm0..xmm3 */
    sub     $FRAME_SIZE, %rsp

    /* arguments:
       rdi = n
       rsi = q
       rdx = shock
       rcx = hybrid
       xmm0 = tiny
       xmm1 = smalldens
       xmm2 = smallpres
       xmm3 = cvisc
       r8   = flux
    */
    mov     %rdi, %rbx          /* n */
    mov     %rsi, %r12          /* q */
    mov     %rdx, %r13          /* shock */
    mov     %rcx, %r14          /* hybrid */
    mov     %r8,  %r15          /* flux */

    movsd   %xmm0, OFF_TINY(%rsp)
    movsd   %xmm1, OFF_SMALLDENS(%rsp)
    movsd   %xmm2, OFF_SMALLPRES(%rsp)
    movsd   %xmm3, OFF_CVISC(%rsp)
    mov     %rbx, OFF_N(%rsp)

    /* c = -1 */
    mov     $-1, %r9
    mov     %r9, OFF_C(%rsp)

.Lloop_c:
    mov     OFF_C(%rsp), %r9
    cmp     %rbx, %r9
    jg      .Ldone_loop

    /* ---- compute flattening f for cell c into xmm10 (we'll use stack slot) ---- */
    /* Q(i,v) = q[7*(i+3)+v], address = r12 + 8*(7*(i+3)+v) */
    /* i = c */
    mov     %r9, %r10           /* r10 = c */
    /* compute base index for i = c: idx = 7*(c+3) */
    lea     3(%r10), %rax
    imul    $7, %rax, %rax      /* idx(i) */
    lea     (%r12,%rax,8), %r11 /* r11 = &Q(c,0) */

    /* addresses for i-2,i-1,i,i+1,i+2 (cell base pointers) */
    /* we'll compute pointer for offset k relative to c: &Q(c+k,0) = r11 + 8*7*k = r11 + 56*k */
    /* dp = Q(i+1,PRES) - Q(i-1,PRES) */
    movsd   56+8*PRES(%r11), %xmm0   /* Q(i+1,PRES) */
    movsd   -56+8*PRES(%r11), %xmm1  /* Q(i-1,PRES) */
    subsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm4              /* dp (signed) */
    /* abs */
    xorpd   %xmm2, %xmm2
    movapd  %xmm4, %xmm0
    subsd   %xmm4, %xmm2              /* -dp */
    maxsd   %xmm2, %xmm0
    movapd  %xmm0, %xmm4              /* dp = |dp| */

    movsd   112+8*PRES(%r11), %xmm0   /* Q(i+2,PRES) */
    movsd   -112+8*PRES(%r11), %xmm1  /* Q(i-2,PRES) */
    subsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm5
    xorpd   %xmm2, %xmm2
    subsd   %xmm5, %xmm2
    maxsd   %xmm2, %xmm0
    movapd  %xmm0, %xmm5              /* dp2 = |dp2| */

    /* b = dp / max(dp2, 1e-99) */
    movsd   .Lc_1e_99(%rip), %xmm6
    movapd  %xmm5, %xmm0
    maxsd   %xmm6, %xmm0              /* max(dp2,1e-99) */
    movapd  %xmm4, %xmm1
    divsd   %xmm0, %xmm1              /* b */
    movapd  %xmm1, %xmm7              /* b */

    /* z = dp / (Q(i,GAMC)*Q(i,PRES)) */
    movsd   8*GAMC(%r11), %xmm0
    movsd   8*PRES(%r11), %xmm1
    mulsd   %xmm1, %xmm0
    movapd  %xmm4, %xmm1
    divsd   %xmm0, %xmm1              /* z */
    movapd  %xmm1, %xmm8               /* z */

    /* a = (0.85 - b)/0.10, clamp [0,1] */
    movsd   .Lc_0_85(%rip), %xmm0
    subsd   %xmm7, %xmm0
    movsd   .Lc_0_10(%rip), %xmm1
    divsd   %xmm1, %xmm0
    movsd   .Lc_1_0(%rip), %xmm1
    minsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm9               /* a */

    /* f = 1.0 default */
    movsd   .Lc_1_0(%rip), %xmm10

    /* if Q(i+1,VELX) < Q(i,VELX): compute fz, f = max(a,fz) */
    movsd   56+8*VELX(%r11), %xmm0     /* Q(i+1,VELX) */
    movsd   8*VELX(%r11), %xmm1        /* Q(i,VELX) */
    comisd  %xmm1, %xmm0
    jae     .Lflat_after
    /* fz = (0.75 - z)/0.50, min with 1.0 */
    movsd   .Lc_0_75(%rip), %xmm0
    subsd   %xmm8, %xmm0
    movsd   .Lc_0_50(%rip), %xmm2
    divsd   %xmm2, %xmm0
    movsd   .Lc_1_0(%rip), %xmm2
    minsd   %xmm2, %xmm0               /* fz */
    movapd  %xmm9, %xmm1               /* a */
    maxsd   %xmm0, %xmm1               /* f = max(a,fz) */
    movapd  %xmm1, %xmm10
.Lflat_after:
    /* f = min(f, 1.0) */
    movsd   .Lc_1_0(%rip), %xmm1
    minsd   %xmm1, %xmm10
    /* store f on stack temp (reuse OFF_F area start as scratch before use) */
    movsd   %xmm10, -8(%rsp)   /* scratch below our frame vars; safe since not used elsewhere at this point */

    /* ---- reconstruct: loop v = 0..6 ---- */
    /* r11 = &Q(c,0). For v, s_k = *(r11 + 56*k + 8*v) for k in -2..2 */
    xor     %r8, %r8           /* v = 0 */
.Lrecon_loop:
    cmp     $7, %r8
    jge     .Lrecon_done
    lea     (%r11,%r8,8), %rax  /* pointer to Q(c,v) */
    movsd   -112(%rax), %xmm0   /* s0 = Q(i-2,v) */
    movsd   -56(%rax), %xmm1    /* s1 = Q(i-1,v) */
    movsd   (%rax), %xmm2       /* s2 = Q(i,v) */
    movsd   56(%rax), %xmm3     /* s3 = Q(i+1,v) */
    movsd   112(%rax), %xmm4    /* s4 = Q(i+2,v) */

    /* cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movapd  %xmm0, %xmm5
    mulsd   .Lc_2(%rip), %xmm5
    movapd  %xmm1, %xmm6
    mulsd   .Lc_7(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .Lc_11(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lc_6(%rip), %xmm5
    movsd   %xmm5, OFF_UL(%rsp)      /* reuse OFF_UL temporarily as cp1 slot */

    /* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
    movapd  %xmm1, %xmm5
    xorpd   .Lc_signmask(%rip), %xmm5   /* -s1 */
    movapd  %xmm2, %xmm6
    mulsd   .Lc_5(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm3, %xmm6
    mulsd   .Lc_2(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lc_6(%rip), %xmm5
    movsd   %xmm5, OFF_UR(%rsp)      /* cp2 temp */

    /* cp3 = (2*s2 + 5*s3 - s4)/6 */
    movapd  %xmm2, %xmm5
    mulsd   .Lc_2(%rip), %xmm5
    movapd  %xmm3, %xmm6
    mulsd   .Lc_5(%rip), %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm4, %xmm5
    divsd   .Lc_6(%rip), %xmm5
    movsd   %xmm5, OFF_FL(%rsp)      /* cp3 temp */

    /* cm1 = (-s0 + 5*s1 + 2*s2)/6 */
    movapd  %xmm0, %xmm5
    xorpd   .Lc_signmask(%rip), %xmm5
    movapd  %xmm1, %xmm6
    mulsd   .Lc_5(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .Lc_2(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lc_6(%rip), %xmm5
    movsd   %xmm5, OFF_FR(%rsp)     /* cm1 temp */

    /* cm2 = (2*s1 + 5*s2 - s3)/6 */
    movapd  %xmm1, %xmm5
    mulsd   .Lc_2(%rip), %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .Lc_5(%rip), %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm3, %xmm5
    divsd   .Lc_6(%rip), %xmm5
    movsd   %xmm5, OFF_US(%rsp)    /* cm2 temp */

    /* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movapd  %xmm2, %xmm5
    mulsd   .Lc_11(%rip), %xmm5
    movapd  %xmm3, %xmm6
    mulsd   .Lc_7(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm4, %xmm6
    mulsd   .Lc_2(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lc_6(%rip), %xmm5
    movsd   %xmm5, OFF_UA(%rsp)   /* cm3 temp */

    /* b1: t = s0-2s1+s2, u = s0-4s1+3s2 */
    movapd  %xmm0, %xmm5          /* s0 */
    movapd  %xmm1, %xmm6
    mulsd   .Lc_2(%rip), %xmm6
    subsd   %xmm6, %xmm5          /* s0-2s1 */
    addsd   %xmm2, %xmm5          /* t */
    movapd  %xmm5, %xmm6
    mulsd   %xmm6, %xmm6          /* t*t */
    mulsd   .Lc_13_12(%rip), %xmm6

    movapd  %xmm0, %xmm5
    movapd  %xmm1, %xmm15
    mulsd   .Lc_4(%rip), %xmm15
    subsd   %xmm15, %xmm5         /* s0-4s1 */
    movapd  %xmm2, %xmm15
    mulsd   .Lc_3(%rip), %xmm15
    addsd   %xmm15, %xmm5         /* u */
    mulsd   %xmm5, %xmm5          /* u*u */
    mulsd   .Lc_0_25(%rip), %xmm5
    addsd   %xmm5, %xmm6          /* b1 */
    movsd   %xmm6, OFF_UB(%rsp)   /* b1 temp */

    /* b2: t = s1-2s2+s3, u = s1 - s3 */
    movapd  %xmm1, %xmm5
    movapd  %xmm2, %xmm15
    mulsd   .Lc_2(%rip), %xmm15
    subsd   %xmm15, %xmm5
    addsd   %xmm3, %xmm5          /* t */
    movapd  %xmm5, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc_13_12(%rip), %xmm6
    movapd  %xmm1, %xmm5
    subsd   %xmm3, %xmm5          /* u = s1-s3 */
    mulsd   %xmm5, %xmm5
    mulsd   .Lc_0_25(%rip), %xmm5
    addsd   %xmm5, %xmm6          /* b2 */
    movsd   %xmm6, OFF_F(%rsp)   /* b2 temp */

    /* b3: t = s2-2s3+s4, u = 3s2-4s3+s4 */
    movapd  %xmm2, %xmm5
    movapd  %xmm3, %xmm15
    mulsd   .Lc_2(%rip), %xmm15
    subsd   %xmm15, %xmm5
    addsd   %xmm4, %xmm5          /* t */
    movapd  %xmm5, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc_13_12(%rip), %xmm6

    movapd  %xmm2, %xmm5
    mulsd   .Lc_3(%rip), %xmm5
    movapd  %xmm3, %xmm15
    mulsd   .Lc_4(%rip), %xmm15
    subsd   %xmm15, %xmm5
    addsd   %xmm4, %xmm5          /* u */
    mulsd   %xmm5, %xmm5
    mulsd   .Lc_0_25(%rip), %xmm5
    addsd   %xmm5, %xmm6          /* b3 */
    /* b1,b2,b3 currently in OFF_UB, OFF_F, xmm6(b3) */
    movsd   OFF_UB(%rsp), %xmm7   /* b1 */
    movsd   OFF_F(%rsp), %xmm8    /* b2 */
    movapd  %xmm6, %xmm9          /* b3 */

    /* tau = |b1-b3| */
    movapd  %xmm7, %xmm10
    subsd   %xmm9, %xmm10
    movapd  %xmm10, %xmm11
    xorpd   .Lc_signmask(%rip), %xmm11
    maxsd   %xmm11, %xmm10         /* tau */

    /* b1 = 1 + tau/(b1+1e-36) */
    movsd   .Lc_1e_36(%rip), %xmm12
    movapd  %xmm7, %xmm13
    addsd   %xmm12, %xmm13
    movapd  %xmm10, %xmm14
    divsd   %xmm13, %xmm14
    movsd   .Lc_1_0(%rip), %xmm13
    addsd   %xmm13, %xmm14
    movapd  %xmm14, %xmm7          /* new b1 */

    movapd  %xmm8, %xmm13
    addsd   %xmm12, %xmm13
    movapd  %xmm10, %xmm14
    divsd   %xmm13, %xmm14
    movsd   .Lc_1_0(%rip), %xmm13
    addsd   %xmm13, %xmm14
    movapd  %xmm14, %xmm8          /* new b2 */

    movapd  %xmm9, %xmm13
    addsd   %xmm12, %xmm13
    movapd  %xmm10, %xmm14
    divsd   %xmm13, %xmm14
    movsd   .Lc_1_0(%rip), %xmm13
    addsd   %xmm13, %xmm14
    movapd  %xmm14, %xmm9          /* new b3 */

    /* store b1,b2,b3 for reuse since register pressure high */
    movsd   %xmm7, OFF_UB(%rsp)
    movsd   %xmm8, OFF_F(%rsp)
    movsd   %xmm9, OFF_US(%rsp)    /* reuse OFF_US (cm2 no longer needed after this point? we still need cm2! )*/
    /* NOTE: cm1, cm2, cm3 are in OFF_FR, OFF_US, OFF_UA - but OFF_US just got overwritten with b3!
       Fix: use different temp slots for b1,b2,b3 to avoid clobbering cm1/cm2/cm3. */

    /* --- Correction: store b1,b2,b3 into OFF_UL/OFF_UR/OFF_FL? those hold cp1,cp2,cp3 which
       are still needed. We need fresh scratch. Use -16(%rsp) and -24(%rsp) and -32(%rsp)
       (below our frame, in the red zone-ish area we reserved via extra sub). To be safe
       we instead keep b1,b2,b3 in xmm7,xmm8,xmm9 without spilling, and keep cp1/cp2/cp3/cm1/cm2/cm3
       in their original stack slots (OFF_UL,OFF_UR,OFF_FL for cp1/cp2/cp3; OFF_FR,OFF_US,OFF_UA
       for cm1/cm2/cm3), and simply avoid spilling b3 into OFF_US. */
    /* undo the bad store: recompute isn't necessary because we kept xmm7,8,9 live - just don't use
       the OFF_US store result; proceed using registers xmm7(b1),xmm8(b2),xmm9(b3) directly. */

    /* w1=0.1*b1, w2=0.6*b2, w3=0.3*b3 ; sum ; up */
    movapd  %xmm7, %xmm10
    mulsd   .Lc_0_1(%rip), %xmm10   /* w1 */
    movapd  %xmm8, %xmm11
    mulsd   .Lc_0_6(%rip), %xmm11   /* w2 */
    movapd  %xmm9, %xmm12
    mulsd   .Lc_0_3(%rip), %xmm12   /* w3 */
    movapd  %xmm10, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm12, %xmm13          /* sum */

    movsd   OFF_UL(%rsp), %xmm0     /* cp1 */
    movsd   OFF_UR(%rsp), %xmm1     /* cp2 */
    movsd   OFF_FL(%rsp), %xmm2     /* cp3 */

    movapd  %xmm10, %xmm3
    divsd   %xmm13, %xmm3
    mulsd   %xmm0, %xmm3             /* term1 */
    movapd  %xmm11, %xmm4
    divsd   %xmm13, %xmm4
    mulsd   %xmm1, %xmm4
    addsd   %xmm4, %xmm3
    movapd  %xmm12, %xmm4
    divsd   %xmm13, %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm3             /* up */
    movsd   %xmm3, OFF_UL(%rsp)      /* store up (reuse slot, cp1 no longer needed) */

    /* w1=0.3*b1, w2=0.6*b2, w3=0.1*b3 ; sum ; um */
    movapd  %xmm7, %xmm10
    mulsd   .Lc_0_3(%rip), %xmm10
    movapd  %xmm8, %xmm11
    mulsd   .Lc_0_6(%rip), %xmm11
    movapd  %xmm9, %xmm12
    mulsd   .Lc_0_1(%rip), %xmm12
    movapd  %xmm10, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm12, %xmm13           /* sum */

    movsd   OFF_FR(%rsp), %xmm0      /* cm1 */
    movsd   OFF_US(%rsp), %xmm1      /* cm2 -- but we clobbered OFF_US earlier! */
    movsd   OFF_UA(%rsp), %xmm2      /* cm3 */

    /* Since OFF_US got clobbered above with b3, we must not rely on it for cm2.
       Fix by recomputing cm2 here from s1,s2,s3 again (cheap). */
    movapd  %xmm1, %xmm1  /* placeholder, will overwrite below */
    movsd   -56(%rax), %xmm1          /* s1 */
    movsd   (%rax), %xmm5             /* s2 */
    movsd   56(%rax), %xmm6           /* s3 */
    movapd  %xmm1, %xmm1
    mulsd   .Lc_2(%rip), %xmm1
    movapd  %xmm5, %xmm15
    mulsd   .Lc_5(%rip), %xmm15
    addsd   %xmm15, %xmm1
    subsd   %xmm6, %xmm1              /* cm2 recomputed */

    movapd  %xmm10, %xmm3
    divsd   %xmm13, %xmm3
    mulsd   %xmm0, %xmm3
    movapd  %xmm11, %xmm4
    divsd   %xmm13, %xmm4
    mulsd   %xmm1, %xmm4
    addsd   %xmm4, %xmm3
    movapd  %xmm12, %xmm4
    divsd   %xmm13, %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm3              /* um */

    movsd   OFF_UL(%rsp), %xmm0       /* up */
    movsd   -8(%rsp), %xmm6           /* f */
    movsd   .Lc_1_0(%rip), %xmm1
    subsd   %xmm6, %xmm1              /* 1-f */

    /* um = f*um + (1-f)*s2 */
    movapd  %xmm3, %xmm2
    mulsd   %xmm6, %xmm2
    movapd  %xmm1, %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2              /* um final */

    /* up = f*up + (1-f)*s2 */
    movapd  %xmm0, %xmm3
    mulsd   %xmm6, %xmm3
    movapd  %xmm1, %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm3               /* up final */

    movsd   (%rax), %xmm5              /* s2 */
    /* if (up-s2)*(s2-um) <= 0 then um=s2, up=s2 */
    movapd  %xmm3, %xmm0
    subsd   %xmm5, %xmm0               /* up-s2 */
    movapd  %xmm5, %xmm1
    subsd   %xmm2, %xmm1               /* s2-um */
    mulsd   %xmm1, %xmm0                /* product */
    xorpd   %xmm4, %xmm4
    comisd  %xmm4, %xmm0
    ja      .Lkeep
    movapd  %xmm5, %xmm2
    movapd  %xmm5, %xmm3
.Lkeep:
    movsd   %xmm2, OFF_QM(%rsp,%r8,8)
    movsd   %xmm3, OFF_QP(%rsp,%r8,8)

    inc     %r8
    jmp     .Lrecon_loop
.Lrecon_done:

    /* clamp qm/qp DENS and PRES to small values */
    movsd   OFF_SMALLDENS(%rsp), %xmm0
    movsd   OFF_QM+8*DENS(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, OFF_QM+8*DENS(%rsp)
    movsd   OFF_SMALLPRES(%rsp), %xmm0
    movsd   OFF_QM+8*PRES(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, OFF_QM+8*PRES(%rsp)

    movsd   OFF_SMALLDENS(%rsp), %xmm0
    movsd   OFF_QP+8*DENS(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, OFF_QP+8*DENS(%rsp)
    movsd   OFF_SMALLPRES(%rsp), %xmm0
    movsd   OFF_QP+8*PRES(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, OFF_QP+8*PRES(%rsp)

    /* ---- if (c >= 0) do riemann and viscosity ---- */
    mov     OFF_C(%rsp), %r9
    cmp     $0, %r9
    jl      .Lskip_face

    /* determine hll flag: hybrid && (shock[c] || shock[c+1]) ; shock index i+1 for cell i
       shock array has n+2 elements, shock[i+1] corresponds to cell i, -1<=i<=n.
       So shock[c] (array index c+1) corresponds to cell c... wait careful:
       shock[i+1] is for cell i. We need shock[c] meaning cell-index c's flag => array idx c+1.
       We need shock[c] || shock[c+1] in cell-index terms per problem statement (shock[c], shock[c+1]
       directly as C array indices in the pseudocode, which already uses array indexing, not cell
       indexing conversion. The given pseudocode: shock[c] || shock[c+1] -- these are direct array
       accesses (shock has n+2 elements, valid indices 0..n+1). c ranges 0..n so c+1 <= n+1: valid. */
    xor     %eax, %eax
    cmp     $0, %r14
    je      .Lhll_computed
    mov     (%r13,%r9,8), %rax       /* shock[c] */
    test    %rax, %rax
    jnz     .Lhll_is1
    lea     1(%r9), %r10
    mov     (%r13,%r10,8), %rax      /* shock[c+1] */
    test    %rax, %rax
    jz      .Lhll_is0
.Lhll_is1:
    mov     $1, %eax
    jmp     .Lhll_computed
.Lhll_is0:
    xor     %eax, %eax
.Lhll_computed:
    mov     %eax, %r10d             /* hll flag in r10d */

    /* ---- riemann(prevp, qm, hll, tiny, F) ; F = local OFF_F buffer ---- */
    /* L = OFF_PREVP, R = OFF_QM */
    lea     OFF_PREVP(%rsp), %rdi
    lea     OFF_QM(%rsp), %rsi

    /* m = min(L.DENS,R.DENS,L.PRES,R.PRES) */
    movsd   8*DENS(%rdi), %xmm0
    movsd   8*DENS(%rsi), %xmm1
    minsd   %xmm1, %xmm0
    movsd   8*PRES(%rdi), %xmm1
    minsd   %xmm1, %xmm0
    movsd   8*PRES(%rsi), %xmm1
    minsd   %xmm1, %xmm0
    movsd   OFF_TINY(%rsp), %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lriemann_normal

    /* m < tiny: F = 0 */
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, OFF_F+0(%rsp)
    movsd   %xmm0, OFF_F+8(%rsp)
    movsd   %xmm0, OFF_F+16(%rsp)
    movsd   %xmm0, OFF_F+24(%rsp)
    movsd   %xmm0, OFF_F+32(%rsp)
    jmp     .Lriemann_done

.Lriemann_normal:
    /* al = sqrt(L.GAMC*L.PRES/L.DENS) */
    movsd   8*GAMC(%rdi), %xmm0
    mulsd   8*PRES(%rdi), %xmm0
    divsd   8*DENS(%rdi), %xmm0
    sqrtsd  %xmm0, %xmm0            /* al */
    movsd   8*GAMC(%rsi), %xmm1
    mulsd   8*PRES(%rsi), %xmm1
    divsd   8*DENS(%rsi), %xmm1
    sqrtsd  %xmm1, %xmm1            /* ar */

    movsd   8*VELX(%rdi), %xmm2     /* L.VELX */
    movsd   8*VELX(%rsi), %xmm3     /* R.VELX */
    movapd  %xmm2, %xmm4
    subsd   %xmm0, %xmm4            /* L.VELX - al */
    movapd  %xmm3, %xmm5
    subsd   %xmm1, %xmm5            /* R.VELX - ar */
    movapd  %xmm4, %xmm6
    minsd   %xmm5, %xmm6            /* sl */

    movapd  %xmm2, %xmm7
    addsd   %xmm0, %xmm7            /* L.VELX+al */
    movapd  %xmm3, %xmm8
    addsd   %xmm1, %xmm8            /* R.VELX+ar */
    movapd  %xmm7, %xmm9
    maxsd   %xmm8, %xmm9            /* sr */

    movsd   %xmm6, OFF_UB(%rsp)     /* sl temp (OFF_UB free now, recon done) */
    movsd   %xmm9, OFF_UA(%rsp)     /* sr temp */

    /* cons(L,ul) */
    lea     OFF_UL(%rsp), %r8
    call    .Lcons_from_rdi
    /* cons(R,ur) */
    mov     %rsi, %rdi
    lea     OFF_UR(%rsp), %r8
    call    .Lcons_from_rdi
    /* restore rdi/rsi (cons clobbers rdi via mov, need to restore for L) */
    lea     OFF_PREVP(%rsp), %rdi
    lea     OFF_QM(%rsp), %rsi

    /* phys(L, ul, fl) */
    movsd   OFF_UL(%rsp), %xmm0
    movsd   8*VELX(%rdi), %xmm10    /* un = L.VELX */
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, OFF_FL(%rsp)
    movsd   OFF_UL+8(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   8*PRES(%rdi), %xmm0
    movsd   %xmm0, OFF_FL+8(%rsp)
    movsd   OFF_UL+16(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, OFF_FL+16(%rsp)
    movsd   OFF_UL+24(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, OFF_FL+24(%rsp)
    movsd   OFF_UL+32(%rsp), %xmm0
    addsd   8*PRES(%rdi), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, OFF_FL+32(%rsp)

    /* phys(R, ur, fr) */
    movsd   8*VELX(%rsi), %xmm10
    movsd   OFF_UR(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, OFF_FR(%rsp)
    movsd   OFF_UR+8(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   8*PRES(%rsi), %xmm0
    movsd   %xmm0, OFF_FR+8(%rsp)
    movsd   OFF_UR+16(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, OFF_FR+16(%rsp)
    movsd   OFF_UR+24(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, OFF_FR+24(%rsp)
    movsd   OFF_UR+32(%rsp), %xmm0
    addsd   8*PRES(%rsi), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, OFF_FR+32(%rsp)

    movsd   OFF_UB(%rsp), %xmm11    /* sl */
    movsd   OFF_UA(%rsp), %xmm12    /* sr */

    test    %r10d, %r10d
    jz      .Lriemann_exact

    /* HLL branch */
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm11
    ja      .Lhll_left
    comisd  %xmm12, %xmm0
    ja      .Lhll_right
    /* middle */
    movapd  %xmm12, %xmm13
    subsd   %xmm11, %xmm13          /* sr-sl */
    mov     $0, %r9
.Lhll_mid_loop:
    cmp     $5, %r9
    jge     .Lriemann_done
    movsd   OFF_FL(%rsp,%r9,8), %xmm0
    mulsd   %xmm12, %xmm0           /* sr*fl */
    movsd   OFF_FR(%rsp,%r9,8), %xmm1
    mulsd   %xmm11, %xmm1           /* sl*fr */
    subsd   %xmm1, %xmm0
    movapd  %xmm12, %xmm2
    mulsd   %xmm11, %xmm2           /* sr*sl */
    movsd   OFF_UR(%rsp,%r9,8), %xmm3
    subsd   OFF_UL(%rsp,%r9,8), %xmm3  /* ur-ul */
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm13, %xmm0
    movsd   %xmm0, OFF_F(%rsp,%r9,8)
    inc     %r9
    jmp     .Lhll_mid_loop

.Lhll_left:
    mov     $0, %r9
.Lhll_left_loop:
    cmp     $5, %r9
    jge     .Lriemann_done
    movsd   OFF_FL(%rsp,%r9,8), %xmm0
    movsd   %xmm0, OFF_F(%rsp,%r9,8)
    inc     %r9
    jmp     .Lhll_left_loop
.Lhll_right:
    mov     $0, %r9
.Lhll_right_loop:
    cmp     $5, %r9
    jge     .Lriemann_done
    movsd   OFF_FR(%rsp,%r9,8), %xmm0
    movsd   %xmm0, OFF_F(%rsp,%r9,8)
    inc     %r9
    jmp     .Lhll_right_loop

.Lriemann_exact:
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm11
    jae     .Lexact_left
    comisd  %xmm12, %xmm0
    ja      .Lexact_right

    /* middle (star) region */
    movsd   8*DENS(%rdi), %xmm0
    movapd  %xmm11, %xmm1
    subsd   8*VELX(%rdi), %xmm1
    mulsd   %xmm1, %xmm0             /* lm = L.DENS*(sl-L.VELX) */
    movsd   %xmm0, OFF_US(%rsp)      /* lm temp slot */

    movsd   8*DENS(%rsi), %xmm1
    movapd  %xmm12, %xmm2
    subsd   8*VELX(%rsi), %xmm2
    mulsd   %xmm2, %xmm1              /* rm */
    movsd   %xmm1, OFF_US+8(%rsp)     /* rm temp */

    /* contact = (rm*R.VELX - lm*L.VELX + L.PRES - R.PRES) / (rm-lm) */
    movsd   8*VELX(%rsi), %xmm2
    mulsd   %xmm1, %xmm2              /* rm*R.VELX */
    movsd   8*VELX(%rdi), %xmm3
    mulsd   %xmm0, %xmm3              /* lm*L.VELX */
    subsd   %xmm3, %xmm2
    addsd   8*PRES(%rdi), %xmm2
    subsd   8*PRES(%rsi), %xmm2
    movapd  %xmm1, %xmm3
    subsd   %xmm0, %xmm3              /* rm-lm */
    divsd   %xmm3, %xmm2               /* contact */
    movsd   %xmm2, OFF_US+16(%rsp)     /* contact temp */

    /* pstar = lm*(contact-L.VELX) + L.PRES */
    movapd  %xmm2, %xmm3
    subsd   8*VELX(%rdi), %xmm3
    mulsd   %xmm0, %xmm3
    addsd   8*PRES(%rdi), %xmm3
    movsd   %xmm3, OFF_US+24(%rsp)     /* pstar temp */

    xorpd   %xmm4, %xmm4
    comisd  %xmm4, %xmm2
    jae     .Lcontact_pos

    /* contact < 0: use R, sr */
    /* star(R, ur, sr, contact, pstar, us) */
    movsd   8*VELX(%rsi), %xmm0        /* un */
    movapd  %xmm12, %xmm1
    subsd   %xmm0, %xmm1                /* numer = bound-un, bound=sr */
    movsd   OFF_US+16(%rsp), %xmm2      /* contact */
    movapd  %xmm12, %xmm3
    subsd   %xmm2, %xmm3                 /* denom = bound-contact */

    movsd   8*DENS(%rsi), %xmm4
    mulsd   %xmm1, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, OFF_US+32(%rsp)       /* us0 (we'll store full us array into OFF_UA region to avoid clobber) */
    /* We need us[0..4]; let's write into OFF_UA (freed) as us array (5 doubles -> needs 40 bytes, OFF_UA has 40) */
    movsd   %xmm4, OFF_UA(%rsp)          /* us0 */

    movsd   OFF_UR+16(%rsp), %xmm5       /* ur[2] */
    mulsd   %xmm1, %xmm5
    divsd   %xmm3, %xmm5
    movsd   %xmm5, OFF_UA+16(%rsp)       /* us2 */

    movsd   OFF_UR+24(%rsp), %xmm6       /* ur[3] */
    mulsd   %xmm1, %xmm6
    divsd   %xmm3, %xmm6
    movsd   %xmm6, OFF_UA+24(%rsp)       /* us3 */

    movapd  %xmm4, %xmm7
    mulsd   %xmm2, %xmm7                  /* us1 = us0*contact */
    movsd   %xmm7, OFF_UA+8(%rsp)

    movsd   OFF_UR+32(%rsp), %xmm0        /* ur[4] */
    mulsd   %xmm1, %xmm0                   /* ur[4]*numer */
    movsd   OFF_US+24(%rsp), %xmm8         /* pstar */
    mulsd   %xmm2, %xmm8                    /* pstar*contact */
    addsd   %xmm8, %xmm0
    movsd   8*PRES(%rsi), %xmm9
    movsd   8*VELX(%rsi), %xmm10
    mulsd   %xmm10, %xmm9                  /* R.PRES*un */
    subsd   %xmm9, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, OFF_UA+32(%rsp)         /* us4 */

    /* F = fr + sr*(us-ur) */
    mov     $0, %r9
.LstarR_loop:
    cmp     $5, %r9
    jge     .Lriemann_done
    movsd   OFF_UA(%rsp,%r9,8), %xmm0
    subsd   OFF_UR(%rsp,%r9,8), %xmm0
    mulsd   %xmm12, %xmm0
    addsd   OFF_FR(%rsp,%r9,8), %xmm0
    movsd   %xmm0, OFF_F(%rsp,%r9,8)
    inc     %r9
    jmp     .Lstarr_cont
.Lstarr_cont:
    jmp     .LstarR_loop

.Lcontact_pos:
    /* contact>=0: use L, sl */
    movsd   8*VELX(%rdi), %xmm0
    movapd  %xmm11, %xmm1
    subsd   %xmm0, %xmm1                 /* numer = sl - L.VELX */
    movsd   OFF_US+16(%rsp), %xmm2        /* contact */
    movapd  %xmm11, %xmm3
    subsd   %xmm2, %xmm3                  /* denom = sl-contact */

    movsd   8*DENS(%rdi), %xmm4
    mulsd   %xmm1, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, OFF_UA(%rsp)           /* us0 */

    movsd   OFF_UL+16(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    divsd   %xmm3, %xmm5
    movsd   %xmm5, OFF_UA+16(%rsp)        /* us2 */

    movsd   OFF_UL+24(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    divsd   %xmm3, %xmm6
    movsd   %xmm6, OFF_UA+24(%rsp)        /* us3 */

    movapd  %xmm4, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, OFF_UA+8(%rsp)          /* us1 */

    movsd   OFF_UL+32(%rsp), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   OFF_US+24(%rsp), %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm0
    movsd   8*PRES(%rdi), %xmm9
    movsd   8*VELX(%rdi), %xmm10
    mulsd   %xmm10, %xmm9
    subsd   %xmm9, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, OFF_UA+32(%rsp)         /* us4 */

    mov     $0, %r9
.Lstarl_loop:
    cmp     $5, %r9
    jge     .Lriemann_done
    movsd   OFF_UA(%rsp,%r9,8), %xmm0
    subsd   OFF_UL(%rsp,%r9,8), %xmm0
    mulsd   %xmm11, %xmm0
    addsd   OFF_FL(%rsp,%r9,8), %xmm0
    movsd   %xmm0, OFF_F(%rsp,%r9,8)
    inc     %r9
    jmp     .Lstarl_loop

.Lexact_left:
    mov     $0, %r9
.Lexact_left_loop:
    cmp     $5, %r9
    jge     .Lriemann_done
    movsd   OFF_FL(%rsp,%r9,8), %xmm0
    movsd   %xmm0, OFF_F(%rsp,%r9,8)
    inc     %r9
    jmp     .Lexact_left_loop
.Lexact_right:
    mov     $0, %r9
.Lexact_right_loop:
    cmp     $5, %r9
    jge     .Lriemann_done
    movsd   OFF_FR(%rsp,%r9,8), %xmm0
    movsd   %xmm0, OFF_F(%rsp,%r9,8)
    inc     %r9
    jmp     .Lexact_right_loop

.Lriemann_done:

    /* ---- viscosity ---- */
    movsd   OFF_CVISC(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    je      .Lno_visc

    /* a = &Q(c-1,0) ; b = &Q(c,0) */
    mov     OFF_C(%rsp), %r9
    lea     2(%r9), %rax
    imul    $7, %rax, %rax
    lea     (%r12,%rax,8), %rdi      /* &Q(c-1,0) */
    lea     3(%r9), %rax
    imul    $7, %rax, %rax
    lea     (%r12,%rax,8), %rsi      /* &Q(c,0) */

    movsd   8*VELX(%rdi), %xmm2
    movsd   8*VELX(%rsi), %xmm3
    subsd   %xmm3, %xmm2              /* d = a.VELX - b.VELX */
    xorpd   %xmm4, %xmm4
    maxsd   %xmm4, %xmm2              /* max(d,0) */
    mulsd   OFF_CVISC(%rsp), %xmm2    /* nu */
    movsd   %xmm2, OFF_US(%rsp)       /* nu temp */

    /* ua = cons(a), ub = cons(b) */
    lea     OFF_UA(%rsp), %r8
    call    .Lcons_from_rdi
    mov     %rsi, %rdi
    lea     OFF_UB(%rsp), %r8
    call    .Lcons_from_rdi

    mov     $0, %r9
.Lvisc_loop:
    cmp     $5, %r9
    jge     .Lno_visc
    movsd   OFF_UA(%rsp,%r9,8), %xmm0
    subsd   OFF_UB(%rsp,%r9,8), %xmm0
    mulsd   OFF_US(%rsp), %xmm0
    addsd   OFF_F(%rsp,%r9,8), %xmm0
    movsd   %xmm0, OFF_F(%rsp,%r9,8)
    inc     %r9
    jmp     .Lvisc_loop
.Lno_visc:

    /* write F into flux[5*c .. 5*c+4] */
    mov     OFF_C(%rsp), %r9
    lea     (%r15,%r9,8), %rax
    lea     (%rax,%r9,4), %rax        /* flux + 5*c*8 = flux + 40*c; computed as r9*8*5 via two leas */
    mov     $0, %r10
.Lstore_flux_loop:
    cmp     $5, %r10
    jge     .Lskip_face
    movsd   OFF_F(%rsp,%r10,8), %xmm0
    movsd   %xmm0, (%rax,%r10,8)
    inc     %r10
    jmp     .Lstore_flux_loop

.Lskip_face:

    /* prevp = qp (copy 7 doubles) */
    mov     $0, %r9
.Lcopy_prevp:
    cmp     $7, %r9
    jge     .Lcopy_prevp_done
    movsd   OFF_QP(%rsp,%r9,8), %xmm0
    movsd   %xmm0, OFF_PREVP(%rsp,%r9,8)
    inc     %r9
    jmp     .Lcopy_prevp
.Lcopy_prevp_done:

    mov     OFF_C(%rsp), %r9
    inc     %r9
    mov     %r9, OFF_C(%rsp)
    jmp     .Lloop_c

.Ldone_loop:
    add     $FRAME_SIZE, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

/* ---- helper: cons from cell at rdi, result stored at [r8] (5 doubles) ----
   u[0]=DENS, u[1]=DENS*VELX, u[2]=DENS*VELY, u[3]=DENS*VELZ,
   u[4]=0.5*DENS*(VELX^2+VELY^2+VELZ^2)+RHOE
   This is a local "subroutine" reached via call/ret but it's not a global
   function and doesn't call anything else, so it satisfies the
   "do not call any other function" rule (it's internal control flow). */
.Lcons_from_rdi:
    movsd   8*DENS(%rdi), %xmm0
    movsd   %xmm0, (%r8)
    movsd   8*VELX(%rdi), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 8(%r8)
    movsd   8*VELY(%rdi), %xmm3
    movapd  %xmm0, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, 16(%r8)
    movsd   8*VELZ(%rdi), %xmm5
    movapd  %xmm0, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 24(%r8)

    movapd  %xmm1, %xmm7
    mulsd   %xmm1, %xmm7            /* velx^2 */
    movapd  %xmm3, %xmm8
    mulsd   %xmm3, %xmm8            /* vely^2 */
    addsd   %xmm8, %xmm7
    movapd  %xmm5, %xmm8
    mulsd   %xmm5, %xmm8            /* velz^2 */
    addsd   %xmm8, %xmm7
    mulsd   %xmm0, %xmm7            /* dens*(sum) */
    mulsd   .Lc_0_5(%rip), %xmm7
    addsd   8*RHOE(%rdi), %xmm7
    movsd   %xmm7, 32(%r8)
    ret

.size ni_faceflux, .-ni_faceflux

.section .rodata
.align 8
.Lc_1e_99:   .double 1e-99
.Lc_1e_36:   .double 1e-36
.Lc_0_85:    .double 0.85
.Lc_0_10:    .double 0.10
.Lc_0_50:    .double 0.50
.Lc_0_75:    .double 0.75
.Lc_1_0:     .double 1.0
.Lc_0_5:     .double 0.5
.Lc_2:       .double 2.0
.Lc_3:       .double 3.0
.Lc_4:       .double 4.0
.Lc_5:       .double 5.0
.Lc_6:       .double 6.0
.Lc_7:       .double 7.0
.Lc_11:      .double 11.0
.Lc_13_12:   .double 1.0833333333333333
.Lc_0_25:    .double 0.25
.Lc_0_1:     .double 0.1
.Lc_0_3:     .double 0.3
.Lc_0_6:     .double 0.6
.align 16
.Lc_signmask: .quad 0x8000000000000000
             .quad 0
