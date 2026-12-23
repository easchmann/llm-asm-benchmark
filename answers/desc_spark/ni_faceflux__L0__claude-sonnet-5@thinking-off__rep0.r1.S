/* ni_faceflux - x86-64 SysV, AT&T syntax */
.text
.globl ni_faceflux

/*
Stack frame layout (relative to our own rsp, after prologue), all fixed offsets:
  0   : tiny
  8   : smalldens
  16  : smallpres
  24  : cvisc
  32  : c (long, current index)
  40  : n (long)
  48  : q (ptr)
  56  : shock (ptr)
  64  : hybrid (long)
  72  : flux (ptr)
  80  : prevp[7]   (80..136)
  144 : qm[7]      (144..200)
  208 : qp[7]      (208..264)
  272 : scratch doubles for various temporaries (plenty of room)
    we will use 272 .. 272+2000 for scratch
Total frame size: round up to e.g. 2400, 32-byte aligned.
*/

.set OFF_TINY,     0
.set OFF_SMALLD,   8
.set OFF_SMALLP,   16
.set OFF_CVISC,    24
.set OFF_C,        32
.set OFF_N,        40
.set OFF_Q,        48
.set OFF_SHOCK,    56
.set OFF_HYBRID,   64
.set OFF_FLUX,     72
.set OFF_PREVP,    80
.set OFF_QM,       144
.set OFF_QP,       208

.set OFF_S,        272    /* s0..s4 : 5*8 = 40 */
.set OFF_CP,       312    /* cp1,cp2,cp3 : 24 */
.set OFF_CM,       336    /* cm1,cm2,cm3 : 24 */
.set OFF_B,        360    /* b1,b2,b3 : 24 */
.set OFF_TAU,      384    /* tau : 8 */
.set OFF_TMP,      392    /* t,u : 16 */
.set OFF_SUM,      408    /* sum,w1,w2,w3 : 32 */
.set OFF_UPUM,     440    /* up,um : 16 */
.set OFF_F,        456    /* f (flattening) : 8 */
.set OFF_AVAL,     464    /* a,b,z : 24 */

.set OFF_FPTR,     496    /* saved F pointer */
.set OFF_HLL,      504    /* hll flag (int, use 8 bytes) */
.set OFF_ALAR,     512    /* al, ar : 16 */
.set OFF_SLSR,     528    /* sl, sr : 16 */
.set OFF_UL,       544    /* ul[5] : 40 */
.set OFF_UR,       584    /* ur[5] : 40 */
.set OFF_FL,       624    /* fl[5] : 40 */
.set OFF_FR,       664    /* fr[5] : 40 */
.set OFF_RES,      704    /* result F temp [5] : 40 */
.set OFF_LMRM,     744    /* lm, rm : 16 */
.set OFF_CONTACT,  760    /* contact : 8 */
.set OFF_PSTAR,    768    /* pstar : 8 */
.set OFF_NUMDEN,   776    /* numer, denom : 16 */
.set OFF_US,       792    /* us[5] : 40 */
.set OFF_LPTR,     832    /* L pointer */
.set OFF_RPTR,     840    /* R pointer */
.set OFF_NU,       848    /* nu : 8 */
.set OFF_UA,       856    /* ua[5] : 40 */
.set OFF_UB,       896    /* ub[5] : 40 */
.set OFF_APTR,     936
.set OFF_BPTR,     944

.set FRAME_SIZE,   1024

.align 16
ni_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    /* 6 pushes = 48 bytes; rsp now at (orig rsp - 8 - 48) = orig-56, need 16-align.
       Before call, rsp was 16-aligned and return addr pushed -> rsp%16==8.
       After 6 pushes (48 bytes, multiple of 16): rsp%16 == 8 still.
       sub FRAME_SIZE (multiple of 16) keeps rsp%16==8. We want rsp%16==0 for calls,
       but we call no functions, so alignment doesn't strictly matter except for
       potential movaps; we use only movsd/scalar ops, so it's fine. */
    sub $FRAME_SIZE, %rsp

    /* save integer args */
    movq %rdi, OFF_N(%rsp)
    movq %rsi, OFF_Q(%rsp)
    movq %rdx, OFF_SHOCK(%rsp)
    movq %rcx, OFF_HYBRID(%rsp)
    movq %r8,  OFF_FLUX(%rsp)

    /* save double args (xmm0..xmm3) */
    movsd %xmm0, OFF_TINY(%rsp)
    movsd %xmm1, OFF_SMALLD(%rsp)
    movsd %xmm2, OFF_SMALLP(%rsp)
    movsd %xmm3, OFF_CVISC(%rsp)

    movq $-1, OFF_C(%rsp)

.Lloop_c:
    movq OFF_C(%rsp), %rax
    movq OFF_N(%rsp), %rbx
    cmp %rbx, %rax
    jg .Ldone

    /* r10 = &Q(c,0) = q + 8*7*(c+3) */
    movq OFF_Q(%rsp), %r13
    movq %rax, %r10
    addq $3, %r10
    imulq $7, %r10, %r10
    leaq (%r13,%r10,8), %r10    /* &Q(c,0) */

    /* ---- flattening ---- */
    /* dp = Q(c+1,PRES) - Q(c-1,PRES); offsets: +1 row = +7*8=56, PRES idx4 => +32 */
    movsd 56+32(%r10), %xmm0
    movsd -56+32(%r10), %xmm1
    subsd %xmm1, %xmm0        /* dp signed */
    /* abs */
    movapd %xmm0, %xmm1
    xorpd %xmm2, %xmm2
    subsd %xmm0, %xmm2
    maxsd %xmm2, %xmm1        /* |dp| */
    movsd %xmm1, OFF_AVAL(%rsp)      /* dp */

    movsd 112+32(%r10), %xmm0
    movsd -112+32(%r10), %xmm1
    subsd %xmm1, %xmm0
    movapd %xmm0, %xmm1
    xorpd %xmm2, %xmm2
    subsd %xmm0, %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, OFF_AVAL+8(%rsp)    /* dp2 */

    movsd OFF_AVAL+8(%rsp), %xmm1
    movsd .Lc_1em99(%rip), %xmm2
    maxsd %xmm2, %xmm1              /* max(dp2,1e-99) */
    movsd OFF_AVAL(%rsp), %xmm0
    divsd %xmm1, %xmm0              /* b */
    movsd %xmm0, OFF_AVAL+16(%rsp)  /* b */

    /* z = dp / (GAMC*PRES) ; GAMC idx5 offset40, PRES idx4 offset32 */
    movsd 40(%r10), %xmm1
    movsd 32(%r10), %xmm2
    mulsd %xmm2, %xmm1
    movsd OFF_AVAL(%rsp), %xmm0
    divsd %xmm1, %xmm0              /* z */
    movsd %xmm0, OFF_F(%rsp)        /* reuse OFF_F temporarily for z */

    /* a = (0.85-b)/0.10 clamp [0,1] */
    movsd .Lc_085(%rip), %xmm0
    subsd OFF_AVAL+16(%rsp), %xmm0
    mulsd .Lc_10(%rip), %xmm0
    movsd .Lc_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm0
    movsd %xmm0, OFF_AVAL+16(%rsp)  /* a */

    movsd .Lc_1(%rip), %xmm3        /* default f = 1.0 */

    /* if Q(c+1,VELX) < Q(c,VELX) */
    movsd 56+8(%r10), %xmm1
    movsd 8(%r10), %xmm2
    comisd %xmm2, %xmm1
    jae .Lskip_f

    movsd .Lc_075(%rip), %xmm0
    subsd OFF_F(%rsp), %xmm0        /* z */
    mulsd .Lc_2(%rip), %xmm0        /* fz */
    movsd .Lc_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd OFF_AVAL+16(%rsp), %xmm1  /* a */
    maxsd %xmm0, %xmm1              /* f = max(a,fz) */
    movsd %xmm1, %xmm3
.Lskip_f:
    movsd .Lc_1(%rip), %xmm1
    minsd %xmm1, %xmm3
    movsd %xmm3, OFF_F(%rsp)        /* final f */

    /* ---- reconstruct loop over v=0..6 ---- */
    xorq %r11, %r11
.Lrecon_loop:
    cmpq $7, %r11
    jge .Lrecon_done

    movsd -112(%r10,%r11,8), %xmm0
    movsd %xmm0, OFF_S(%rsp)
    movsd -56(%r10,%r11,8), %xmm0
    movsd %xmm0, OFF_S+8(%rsp)
    movsd (%r10,%r11,8), %xmm0
    movsd %xmm0, OFF_S+16(%rsp)
    movsd 56(%r10,%r11,8), %xmm0
    movsd %xmm0, OFF_S+24(%rsp)
    movsd 112(%r10,%r11,8), %xmm0
    movsd %xmm0, OFF_S+32(%rsp)

    movsd OFF_S(%rsp), %xmm0      /* s0 */
    movsd OFF_S+8(%rsp), %xmm1    /* s1 */
    movsd OFF_S+16(%rsp), %xmm2   /* s2 */
    movsd OFF_S+24(%rsp), %xmm3   /* s3 */
    movsd OFF_S+32(%rsp), %xmm4   /* s4 */

    /* cp1 = (2*s0 -7*s1+11*s2)/6 */
    movsd %xmm0, %xmm5
    mulsd .Lc_2(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc_7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc_11(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1o6(%rip), %xmm5
    movsd %xmm5, OFF_CP(%rsp)

    /* cp2 = (-s1+5*s2+2*s3)/6 */
    xorpd %xmm5, %xmm5
    subsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc_2(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1o6(%rip), %xmm5
    movsd %xmm5, OFF_CP+8(%rsp)

    /* cp3 = (2*s2+5*s3-s4)/6 */
    movsd %xmm2, %xmm5
    mulsd .Lc_2(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    mulsd .Lc_1o6(%rip), %xmm5
    movsd %xmm5, OFF_CP+16(%rsp)

    /* cm1 = (-s0+5*s1+2*s2)/6 */
    xorpd %xmm5, %xmm5
    subsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc_2(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1o6(%rip), %xmm5
    movsd %xmm5, OFF_CM(%rsp)

    /* cm2 = (2*s1+5*s2-s3)/6 */
    movsd %xmm1, %xmm5
    mulsd .Lc_2(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    mulsd .Lc_1o6(%rip), %xmm5
    movsd %xmm5, OFF_CM+8(%rsp)

    /* cm3 = (11*s2-7*s3+2*s4)/6 */
    movsd %xmm2, %xmm5
    mulsd .Lc_11(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc_7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .Lc_2(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1o6(%rip), %xmm5
    movsd %xmm5, OFF_CM+16(%rsp)

    /* beta1: t=s0-2*s1+s2; u=s0-4*s1+3*s2 */
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc_2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, OFF_TMP(%rsp)

    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .Lc_4(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd .Lc_3(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, OFF_TMP+8(%rsp)

    movsd OFF_TMP(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc_13o12(%rip), %xmm5
    movsd OFF_TMP+8(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc_025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, OFF_B(%rsp)   /* b1 */

    /* beta2: t=s1-2*s2+s3; u=s1-s3 */
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc_2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm5, OFF_TMP(%rsp)

    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    movsd %xmm6, OFF_TMP+8(%rsp)

    movsd OFF_TMP(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc_13o12(%rip), %xmm5
    movsd OFF_TMP+8(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc_025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, OFF_B+8(%rsp)  /* b2 */

    /* beta3: t=s2-2*s3+s4; u=3*s2-4*s3+s4 */
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc_2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, OFF_TMP(%rsp)

    movsd %xmm2, %xmm6
    mulsd .Lc_3(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd .Lc_4(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, OFF_TMP+8(%rsp)

    movsd OFF_TMP(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc_13o12(%rip), %xmm5
    movsd OFF_TMP+8(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc_025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, OFF_B+16(%rsp)  /* b3 */

    /* tau = |b1-b3| */
    movsd OFF_B(%rsp), %xmm5
    subsd OFF_B+16(%rsp), %xmm5
    movapd %xmm5, %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm5, %xmm7
    maxsd %xmm7, %xmm6
    movsd %xmm6, OFF_TAU(%rsp)

    /* b1' = 1 + tau/(b1+1e-36), similarly b2',b3' */
    movsd OFF_B(%rsp), %xmm7
    addsd .Lc_1em36(%rip), %xmm7
    movsd OFF_TAU(%rsp), %xmm6
    divsd %xmm7, %xmm6
    movsd .Lc_1(%rip), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, OFF_B(%rsp)

    movsd OFF_B+8(%rsp), %xmm7
    addsd .Lc_1em36(%rip), %xmm7
    movsd OFF_TAU(%rsp), %xmm6
    divsd %xmm7, %xmm6
    movsd .Lc_1(%rip), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, OFF_B+8(%rsp)

    movsd OFF_B+16(%rsp), %xmm7
    addsd .Lc_1em36(%rip), %xmm7
    movsd OFF_TAU(%rsp), %xmm6
    divsd %xmm7, %xmm6
    movsd .Lc_1(%rip), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, OFF_B+16(%rsp)

    /* up: w1=0.1*b1,w2=0.6*b2,w3=0.3*b3 */
    movsd OFF_B(%rsp), %xmm5
    mulsd .Lc_01(%rip), %xmm5
    movsd OFF_B+8(%rsp), %xmm6
    mulsd .Lc_06(%rip), %xmm6
    movsd OFF_B+16(%rsp), %xmm7
    mulsd .Lc_03(%rip), %xmm7
    movsd %xmm5, OFF_SUM+8(%rsp)   /* w1 */
    movsd %xmm6, OFF_SUM+16(%rsp)  /* w2 */
    movsd %xmm7, OFF_SUM+24(%rsp)  /* w3 */
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm5, OFF_SUM(%rsp)     /* sum */

    movsd OFF_SUM+8(%rsp), %xmm0
    divsd OFF_SUM(%rsp), %xmm0
    mulsd OFF_CP(%rsp), %xmm0
    movsd OFF_SUM+16(%rsp), %xmm1
    divsd OFF_SUM(%rsp), %xmm1
    mulsd OFF_CP+8(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd OFF_SUM+24(%rsp), %xmm1
    divsd OFF_SUM(%rsp), %xmm1
    mulsd OFF_CP+16(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, OFF_UPUM(%rsp)    /* up */

    /* um: w1=0.3*b1,w2=0.6*b2,w3=0.1*b3 */
    movsd OFF_B(%rsp), %xmm5
    mulsd .Lc_03(%rip), %xmm5
    movsd OFF_B+8(%rsp), %xmm6
    mulsd .Lc_06(%rip), %xmm6
    movsd OFF_B+16(%rsp), %xmm7
    mulsd .Lc_01(%rip), %xmm7
    movsd %xmm5, OFF_SUM+8(%rsp)
    movsd %xmm6, OFF_SUM+16(%rsp)
    movsd %xmm7, OFF_SUM+24(%rsp)
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm5, OFF_SUM(%rsp)

    movsd OFF_SUM+8(%rsp), %xmm0
    divsd OFF_SUM(%rsp), %xmm0
    mulsd OFF_CM(%rsp), %xmm0
    movsd OFF_SUM+16(%rsp), %xmm1
    divsd OFF_SUM(%rsp), %xmm1
    mulsd OFF_CM+8(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd OFF_SUM+24(%rsp), %xmm1
    divsd OFF_SUM(%rsp), %xmm1
    mulsd OFF_CM+16(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, OFF_UPUM+8(%rsp)  /* um */

    /* um = f*um + (1-f)*s2 ; up = f*up + (1-f)*s2 */
    movsd OFF_F(%rsp), %xmm3       /* f */
    movsd .Lc_1(%rip), %xmm4
    subsd %xmm3, %xmm4              /* 1-f */

    movsd OFF_UPUM+8(%rsp), %xmm0  /* um */
    mulsd %xmm3, %xmm0
    movsd OFF_S+16(%rsp), %xmm5    /* s2 */
    movsd %xmm5, %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm0             /* um final */

    movsd OFF_UPUM(%rsp), %xmm1    /* up */
    mulsd %xmm3, %xmm1
    movsd %xmm5, %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm1             /* up final */

    /* if (up-s2)*(s2-um) <= 0 then um=s2, up=s2 */
    movsd %xmm1, %xmm6
    subsd %xmm5, %xmm6             /* up-s2 */
    movsd %xmm5, %xmm7
    subsd %xmm0, %xmm7             /* s2-um */
    mulsd %xmm7, %xmm6
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm6
    ja .Lrecon_keep
    movsd %xmm5, %xmm0
    movsd %xmm5, %xmm1
.Lrecon_keep:
    movsd %xmm0, OFF_QM(%rsp,%r11,8)
    movsd %xmm1, OFF_QP(%rsp,%r11,8)

    incq %r11
    jmp .Lrecon_loop

.Lrecon_done:
    /* clamp DENS(idx0), PRES(idx4) */
    movsd OFF_QM(%rsp), %xmm0
    movsd OFF_SMALLD(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_QM(%rsp)
    movsd OFF_QM+32(%rsp), %xmm0
    movsd OFF_SMALLP(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_QM+32(%rsp)

    movsd OFF_QP(%rsp), %xmm0
    movsd OFF_SMALLD(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_QP(%rsp)
    movsd OFF_QP+32(%rsp), %xmm0
    movsd OFF_SMALLP(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_QP+32(%rsp)

    /* ---- if c >= 0: riemann + viscosity ---- */
    movq OFF_C(%rsp), %rax
    cmp $0, %rax
    jl .Lstore_prevp

    movq OFF_FLUX(%rsp), %rdi
    movq %rax, %rcx
    imulq $5, %rcx, %rcx
    leaq (%rdi,%rcx,8), %rdi
    movq %rdi, OFF_FPTR(%rsp)

    /* hll = hybrid && (shock[c] || shock[c+1])  -- shock index: shock[i+1] for cell i */
    movq $0, OFF_HLL(%rsp)
    movq OFF_HYBRID(%rsp), %rdx
    cmp $0, %rdx
    je .Lhllset_done
    movq OFF_SHOCK(%rsp), %r14
    movq %rax, %rcx           /* c */
    addq $1, %rcx             /* shock index for cell c */
    movslq (%r14,%rcx,4), %r8
    movq %rax, %rcx
    addq $2, %rcx             /* shock index for cell c+1 */
    movslq (%r14,%rcx,4), %r9
    orq %r9, %r8
    cmp $0, %r8
    je .Lhllset_done
    movq $1, OFF_HLL(%rsp)
.Lhllset_done:

    /* L = prevp, R = qm */
    leaq OFF_PREVP(%rsp), %r10
    leaq OFF_QM(%rsp), %r11
    movq %r10, OFF_LPTR(%rsp)
    movq %r11, OFF_RPTR(%rsp)

    /* m = min(L.DENS,R.DENS,L.PRES,R.PRES) */
    movsd (%r10), %xmm0
    movsd (%r11), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%r10), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%r11), %xmm1
    minsd %xmm1, %xmm0

    movsd OFF_TINY(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jae .Lriemann_full

    movq OFF_FPTR(%rsp), %rdi
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rdi)
    movsd %xmm0, 8(%rdi)
    movsd %xmm0, 16(%rdi)
    movsd %xmm0, 24(%rdi)
    movsd %xmm0, 32(%rdi)
    jmp .Lafter_riemann

.Lriemann_full:
    movq OFF_LPTR(%rsp), %r10
    movq OFF_RPTR(%rsp), %r11

    movsd 40(%r10), %xmm0
    mulsd 32(%r10), %xmm0
    divsd (%r10), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, OFF_ALAR(%rsp)

    movsd 40(%r11), %xmm0
    mulsd 32(%r11), %xmm0
    divsd (%r11), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, OFF_ALAR+8(%rsp)

    movsd 8(%r10), %xmm0
    subsd OFF_ALAR(%rsp), %xmm0
    movsd 8(%r11), %xmm1
    subsd OFF_ALAR+8(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, OFF_SLSR(%rsp)      /* sl */

    movsd 8(%r10), %xmm0
    addsd OFF_ALAR(%rsp), %xmm0
    movsd 8(%r11), %xmm1
    addsd OFF_ALAR+8(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_SLSR+8(%rsp)    /* sr */

    /* ul = cons(L) */
    movsd (%r10), %xmm0
    movsd %xmm0, OFF_UL(%rsp)
    movsd 8(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UL+8(%rsp)
    movsd 16(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UL+16(%rsp)
    movsd 24(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UL+24(%rsp)
    movsd 8(%r10), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd .Lc_05(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 48(%r10), %xmm1
    movsd %xmm1, OFF_UL+32(%rsp)

    /* ur = cons(R) */
    movsd (%r11), %xmm0
    movsd %xmm0, OFF_UR(%rsp)
    movsd 8(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UR+8(%rsp)
    movsd 16(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UR+16(%rsp)
    movsd 24(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UR+24(%rsp)
    movsd 8(%r11), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r11), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r11), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd .Lc_05(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 48(%r11), %xmm1
    movsd %xmm1, OFF_UR+32(%rsp)

    /* fl = phys(L, ul) */
    movsd 8(%r10), %xmm0  /* un */
    movsd OFF_UL(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_FL(%rsp)
    movsd OFF_UL+8(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 32(%r10), %xmm1
    movsd %xmm1, OFF_FL+8(%rsp)
    movsd OFF_UL+16(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_FL+16(%rsp)
    movsd OFF_UL+24(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_FL+24(%rsp)
    movsd OFF_UL+32(%rsp), %xmm1
    addsd 32(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_FL+32(%rsp)

    /* fr = phys(R, ur) */
    movsd 8(%r11), %xmm0
    movsd OFF_UR(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_FR(%rsp)
    movsd OFF_UR+8(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 32(%r11), %xmm1
    movsd %xmm1, OFF_FR+8(%rsp)
    movsd OFF_UR+16(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_FR+16(%rsp)
    movsd OFF_UR+24(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_FR+24(%rsp)
    movsd OFF_UR+32(%rsp), %xmm1
    addsd 32(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_FR+32(%rsp)

    movq OFF_HLL(%rsp), %rax
    cmp $0, %rax
    jz .Lnot_hll

    /* HLL */
    movsd OFF_SLSR(%rsp), %xmm0      /* sl */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lhll_left
    movsd OFF_SLSR+8(%rsp), %xmm0    /* sr */
    comisd %xmm1, %xmm0
    jb .Lhll_right

    xorq %rcx, %rcx
.Lhll_mix:
    cmp $5, %rcx
    jge .Lcopy_res
    movsd OFF_SLSR+8(%rsp), %xmm0
    movsd OFF_FL(%rsp,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd OFF_SLSR(%rsp), %xmm2
    movsd OFF_FR(%rsp,%rcx,8), %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4
    movsd OFF_UR(%rsp,%rcx,8), %xmm5
    subsd OFF_UL(%rsp,%rcx,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm1
    movsd %xmm0, %xmm6
    subsd %xmm2, %xmm6
    divsd %xmm6, %xmm1
    movsd %xmm1, OFF_RES(%rsp,%rcx,8)
    incq %rcx
    jmp .Lhll_mix

.Lhll_left:
    xorq %rcx, %rcx
.Lhll_left_copy:
    cmp $5, %rcx
    jge .Lcopy_res
    movsd OFF_FL(%rsp,%rcx,8), %xmm0
    movsd %xmm0, OFF_RES(%rsp,%rcx,8)
    incq %rcx
    jmp .Lhll_left_copy

.Lhll_right:
    xorq %rcx, %rcx
.Lhll_right_copy:
    cmp $5, %rcx
    jge .Lcopy_res
    movsd OFF_FR(%rsp,%rcx,8), %xmm0
    movsd %xmm0, OFF_RES(%rsp,%rcx,8)
    incq %rcx
    jmp .Lhll_right_copy

.Lnot_hll:
    movsd OFF_SLSR(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lhllc_left
    movsd OFF_SLSR+8(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb .Lhllc_right

    /* middle */
    movq OFF_LPTR(%rsp), %r10
    movq OFF_RPTR(%rsp), %r11

    movsd (%r10), %xmm0
    movsd OFF_SLSR(%rsp), %xmm1
    subsd 8(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_LMRM(%rsp)      /* lm */

    movsd (%r11), %xmm0
    movsd OFF_SLSR+8(%rsp), %xmm1
    subsd 8(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_LMRM+8(%rsp)    /* rm */

    movsd OFF_LMRM+8(%rsp), %xmm0
    mulsd 8(%r11), %xmm0
    movsd OFF_LMRM(%rsp), %xmm1
    mulsd 8(%r10), %xmm1
    subsd %xmm1, %xmm0
    addsd 32(%r10), %xmm0
    subsd 32(%r11), %xmm0
    movsd OFF_LMRM+8(%rsp), %xmm1
    subsd OFF_LMRM(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, OFF_CONTACT(%rsp)

    movsd OFF_LMRM(%rsp), %xmm1
    movsd OFF_CONTACT(%rsp), %xmm2
    subsd 8(%r10), %xmm2
    mulsd %xmm1, %xmm2
    addsd 32(%r10), %xmm2
    movsd %xmm2, OFF_PSTAR(%rsp)

    movsd OFF_CONTACT(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lhllc_contact_neg

    /* star(L,...) */
    movsd 8(%r10), %xmm0
    movsd OFF_SLSR(%rsp), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, OFF_NUMDEN(%rsp)     /* numer */
    movsd OFF_SLSR(%rsp), %xmm2
    subsd OFF_CONTACT(%rsp), %xmm2
    movsd %xmm2, OFF_NUMDEN+8(%rsp)   /* denom */

    movsd (%r10), %xmm3
    mulsd OFF_NUMDEN(%rsp), %xmm3
    divsd OFF_NUMDEN+8(%rsp), %xmm3
    movsd %xmm3, OFF_US(%rsp)

    movsd OFF_UL+16(%rsp), %xmm3
    mulsd OFF_NUMDEN(%rsp), %xmm3
    divsd OFF_NUMDEN+8(%rsp), %xmm3
    movsd %xmm3, OFF_US+16(%rsp)

    movsd OFF_UL+24(%rsp), %xmm3
    mulsd OFF_NUMDEN(%rsp), %xmm3
    divsd OFF_NUMDEN+8(%rsp), %xmm3
    movsd %xmm3, OFF_US+24(%rsp)

    movsd OFF_US(%rsp), %xmm3
    mulsd OFF_CONTACT(%rsp), %xmm3
    movsd %xmm3, OFF_US+8(%rsp)

    movsd OFF_UL+32(%rsp), %xmm3
    mulsd OFF_NUMDEN(%rsp), %xmm3
    movsd OFF_PSTAR(%rsp), %xmm4
    mulsd OFF_CONTACT(%rsp), %xmm4
    addsd %xmm4, %xmm3
    movsd 32(%r10), %xmm4
    mulsd %xmm0, %xmm4
    subsd %xmm4, %xmm3
    divsd OFF_NUMDEN+8(%rsp), %xmm3
    movsd %xmm3, OFF_US+32(%rsp)

    xorq %rcx, %rcx
.LstarL_F:
    cmp $5, %rcx
    jge .Lcopy_res
    movsd OFF_FL(%rsp,%rcx,8), %xmm0
    movsd OFF_US(%rsp,%rcx,8), %xmm1
    subsd OFF_UL(%rsp,%rcx,8), %xmm1
    mulsd OFF_SLSR(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, OFF_RES(%rsp,%rcx,8)
    incq %rcx
    jmp .LstarL_F

.Lhllc_contact_neg:
    movsd 8(%r11), %xmm0
    movsd OFF_SLSR+8(%rsp), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, OFF_NUMDEN(%rsp)
    movsd OFF_SLSR+8(%rsp), %xmm2
    subsd OFF_CONTACT(%rsp), %xmm2
    movsd %xmm2, OFF_NUMDEN+8(%rsp)

    movsd (%r11), %xmm3
    mulsd OFF_NUMDEN(%rsp), %xmm3
    divsd OFF_NUMDEN+8(%rsp), %xmm3
    movsd %xmm3, OFF_US(%rsp)

    movsd OFF_UR+16(%rsp), %xmm3
    mulsd OFF_NUMDEN(%rsp), %xmm3
    divsd OFF_NUMDEN+8(%rsp), %xmm3
    movsd %xmm3, OFF_US+16(%rsp)

    movsd OFF_UR+24(%rsp), %xmm3
    mulsd OFF_NUMDEN(%rsp), %xmm3
    divsd OFF_NUMDEN+8(%rsp), %xmm3
    movsd %xmm3, OFF_US+24(%rsp)

    movsd OFF_US(%rsp), %xmm3
    mulsd OFF_CONTACT(%rsp), %xmm3
    movsd %xmm3, OFF_US+8(%rsp)

    movsd OFF_UR+32(%rsp), %xmm3
    mulsd OFF_NUMDEN(%rsp), %xmm3
    movsd OFF_PSTAR(%rsp), %xmm4
    mulsd OFF_CONTACT(%rsp), %xmm4
    addsd %xmm4, %xmm3
    movsd 32(%r11), %xmm4
    mulsd %xmm0, %xmm4
    subsd %xmm4, %xmm3
    divsd OFF_NUMDEN+8(%rsp), %xmm3
    movsd %xmm3, OFF_US+32(%rsp)

    xorq %rcx, %rcx
.LstarR_F:
    cmp $5, %rcx
    jge .Lcopy_res
    movsd OFF_FR(%rsp,%rcx,8), %xmm0
    movsd OFF_US(%rsp,%rcx,8), %xmm1
    subsd OFF_UR(%rsp,%rcx,8), %xmm1
    mulsd OFF_SLSR+8(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, OFF_RES(%rsp,%rcx,8)
    incq %rcx
    jmp .LstarR_F

.Lhllc_left:
    xorq %rcx, %rcx
.Lhllc_left_copy:
    cmp $5, %rcx
    jge .Lcopy_res
    movsd OFF_FL(%rsp,%rcx,8), %xmm0
    movsd %xmm0, OFF_RES(%rsp,%rcx,8)
    incq %rcx
    jmp .Lhllc_left_copy

.Lhllc_right:
    xorq %rcx, %rcx
.Lhllc_right_copy:
    cmp $5, %rcx
    jge .Lcopy_res
    movsd OFF_FR(%rsp,%rcx,8), %xmm0
    movsd %xmm0, OFF_RES(%rsp,%rcx,8)
    incq %rcx
    jmp .Lhllc_right_copy

.Lcopy_res:
    movq OFF_FPTR(%rsp), %rdi
    xorq %rcx, %rcx
.Lcopyf:
    cmp $5, %rcx
    jge .Lafter_riemann
    movsd OFF_RES(%rsp,%rcx,8), %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    jmp .Lcopyf

.Lafter_riemann:
    movsd OFF_CVISC(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .Lstore_prevp

    movq OFF_C(%rsp), %rax
    movq OFF_Q(%rsp), %r13
    movq %rax, %r10
    addq $2, %r10
    imulq $7, %r10, %r10
    leaq (%r13,%r10,8), %r10        /* a = &Q(c-1,0) */
    movq %rax, %r11
    addq $3, %r11
    imulq $7, %r11, %r11
    leaq (%r13,%r11,8), %r11        /* b = &Q(c,0) */
    movq %r10, OFF_APTR(%rsp)
    movq %r11, OFF_BPTR(%rsp)

    movsd 8(%r10), %xmm1
    subsd 8(%r11), %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_NU(%rsp)

    movq OFF_APTR(%rsp), %r10
    movsd (%r10), %xmm0
    movsd %xmm0, OFF_UA(%rsp)
    movsd 8(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UA+8(%rsp)
    movsd 16(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UA+16(%rsp)
    movsd 24(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UA+24(%rsp)
    movsd 8(%r10), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd .Lc_05(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 48(%r10), %xmm1
    movsd %xmm1, OFF_UA+32(%rsp)

    movq OFF_BPTR(%rsp), %r11
    movsd (%r11), %xmm0
    movsd %xmm0, OFF_UB(%rsp)
    movsd 8(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UB+8(%rsp)
    movsd 16(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UB+16(%rsp)
    movsd 24(%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_UB+24(%rsp)
    movsd 8(%r11), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r11), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r11), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd .Lc_05(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 48(%r11), %xmm1
    movsd %xmm1, OFF_UB+32(%rsp)

    movq OFF_FPTR(%rsp), %rdi
    xorq %rcx, %rcx
.Lviscloop:
    cmp $5, %rcx
    jge .Lstore_prevp
    movsd (%rdi,%rcx,8), %xmm0
    movsd OFF_UA(%rsp,%rcx,8), %xmm1
    subsd OFF_UB(%rsp,%rcx,8), %xmm1
    mulsd OFF_NU(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    jmp .Lviscloop

.Lstore_prevp:
    xorq %rdx, %rdx
.Lcopy_prevp:
    cmp $7, %rdx
    jge .Lnext_c
    movsd OFF_QP(%rsp,%rdx,8), %xmm0
    movsd %xmm0, OFF_PREVP(%rsp,%rdx,8)
    incq %rdx
    jmp .Lcopy_prevp

.Lnext_c:
    movq OFF_C(%rsp), %rax
    incq %rax
    movq %rax, OFF_C(%rsp)
    jmp .Lloop_c

.Ldone:
    add $FRAME_SIZE, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.Lc_1em99:   .double 1e-99
.Lc_1em36:   .double 1e-36
.Lc_085:     .double 0.85
.Lc_075:     .double 0.75
.Lc_10:      .double 10.0
.Lc_2:       .double 2.0
.Lc_1:       .double 1.0
.Lc_7:       .double 7.0
.Lc_11:      .double 11.0
.Lc_5:       .double 5.0
.Lc_4:       .double 4.0
.Lc_3:       .double 3.0
.Lc_1o6:     .double 0.16666666666666666
.Lc_13o12:   .double 1.0833333333333333
.Lc_025:     .double 0.25
.Lc_01:      .double 0.1
.Lc_06:      .double 0.6
.Lc_03:      .double 0.3
.Lc_05:      .double 0.5
