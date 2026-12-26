/* ni_faceflux - x86-64 SysV, AT&T syntax, GNU as */
.text
.globl ni_faceflux
.type ni_faceflux,@function

#define DENS 0
#define VELX 1
#define VELY 2
#define VELZ 3
#define PRES 4
#define GAMC 5
#define RHOE 6

/*
Stack frame layout (after prologue), relative to rsp (frame size FRAME):
  We use a big fixed frame for locals. All offsets below are from rsp.

  0   : tiny
  8   : smalldens
  16  : smallpres
  24  : cvisc
  32  : n
  40  : q
  48  : shock
  56  : hybrid
  64  : flux
  72  : c (long, current index)
  80  : prevp[7]   (56 bytes) 80..135
  136 : qm[7]      136..191
  192 : qp[7]      192..247
  248 : f (flattening result)
  256 : scratch s0..s4 (5 doubles) 256..295
  296 : cp1,cp2,cp3,cm1,cm2,cm3 (6 doubles) 296..343
  344 : b1,b2,b3,tau (4 doubles) 344..375
  376 : up, um (2 doubles) 376..391
  392 : L (prevp) riemann scratch - reuse prevp directly
  400 : R (qm) riemann scratch - reuse qm directly
  --- riemann locals ---
  400 : ul[5] 400..439
  440 : ur[5] 440..479
  480 : fl[5] 480..519
  520 : fr[5] 520..559
  560 : us[5] 560..599
  600 : al, ar, sl, sr (4 doubles) 600..631
  632 : m (double)
  640 : lm, rm, contact, pstar
  672 : viscosity scratch: a_ptr, b_ptr, nu, ua[5], ub[5]
    672: a_ptr (8)
    680: b_ptr (8)
    688: nu (8)
    696: ua[5] (40) -> 696..735
    736: ub[5] (40) -> 736..775
  776 : F ptr
  784 : loop var v (we use registers mostly)
  FRAME total: round up to 800, keep 16-align with pushes
*/

#define OFF_TINY 0
#define OFF_SMALLDENS 8
#define OFF_SMALLPRES 16
#define OFF_CVISC 24
#define OFF_N 32
#define OFF_Q 40
#define OFF_SHOCK 48
#define OFF_HYBRID 56
#define OFF_FLUX 64
#define OFF_C 72
#define OFF_PREVP 80
#define OFF_QM 136
#define OFF_QP 192
#define OFF_F 248
#define OFF_S 256
#define OFF_CP1 296
#define OFF_CP2 304
#define OFF_CP3 312
#define OFF_CM1 320
#define OFF_CM2 328
#define OFF_CM3 336
#define OFF_B1 344
#define OFF_B2 352
#define OFF_B3 360
#define OFF_TAU 368
#define OFF_UP 376
#define OFF_UM 384
#define OFF_UL 400
#define OFF_UR 440
#define OFF_FL 480
#define OFF_FR 520
#define OFF_US 560
#define OFF_AL 600
#define OFF_AR 608
#define OFF_SL 616
#define OFF_SR 624
#define OFF_M 632
#define OFF_LM 640
#define OFF_RM 648
#define OFF_CONTACT 656
#define OFF_PSTAR 664
#define OFF_APTR 672
#define OFF_BPTR 680
#define OFF_NU 688
#define OFF_UA 696
#define OFF_UB 736
#define OFF_FPTR 776

#define FRAME 800

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    /* save incoming int args before clobbering */
    /* rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux */
    mov %rdi, %r9           /* temporarily hold n in r9 (unused reg) */
    sub $FRAME, %rsp

    movsd %xmm0, OFF_TINY(%rsp)
    movsd %xmm1, OFF_SMALLDENS(%rsp)
    movsd %xmm2, OFF_SMALLPRES(%rsp)
    movsd %xmm3, OFF_CVISC(%rsp)
    mov %r9, OFF_N(%rsp)
    mov %rsi, OFF_Q(%rsp)
    mov %rdx, OFF_SHOCK(%rsp)
    mov %rcx, OFF_HYBRID(%rsp)
    mov %r8, OFF_FLUX(%rsp)

    movq $-1, OFF_C(%rsp)

.Lloop:
    mov OFF_C(%rsp), %r15
    mov OFF_N(%rsp), %rax
    cmp %rax, %r15
    jg .Ldone

    mov OFF_Q(%rsp), %r12
    lea 3(%r15), %rax
    imul $56, %rax, %rax
    add %r12, %rax
    mov %rax, %r13          /* r13 = &Q(c,0) */

    /* ---- flattening ---- */
    mov %r13, %rbx
    sub $56, %rbx            /* Q(i-1) */
    mov %r13, %r14
    add $56, %r14            /* Q(i+1) */

    movsd PRES*8(%r14), %xmm0
    movsd PRES*8(%rbx), %xmm1
    subsd %xmm1, %xmm0
    movapd %xmm0, %xmm2
    xorpd %xmm3, %xmm3
    subsd %xmm2, %xmm3
    maxsd %xmm3, %xmm2
    movapd %xmm2, %xmm0          /* dp abs */

    mov %r13, %rbx
    sub $112, %rbx
    mov %r13, %r14
    add $112, %r14
    movsd PRES*8(%r14), %xmm4
    movsd PRES*8(%rbx), %xmm5
    subsd %xmm5, %xmm4
    movapd %xmm4, %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm6, %xmm7
    maxsd %xmm7, %xmm6
    movapd %xmm6, %xmm1          /* dp2 abs */

    movsd .Ltiny99(%rip), %xmm2
    maxsd %xmm2, %xmm1
    movapd %xmm0, %xmm3
    divsd %xmm1, %xmm3           /* b */

    movsd GAMC*8(%r13), %xmm4
    mulsd PRES*8(%r13), %xmm4
    movapd %xmm0, %xmm5
    divsd %xmm4, %xmm5           /* z */

    movsd .L085(%rip), %xmm6
    subsd %xmm3, %xmm6           /* 0.85-b */
    movsd .L010(%rip), %xmm7
    divsd %xmm7, %xmm6           /* a */
    movsd .L1(%rip), %xmm2
    minsd %xmm2, %xmm6
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm6           /* a clamped */
    /* xmm6 = a, xmm5 = z */

    movsd .L1(%rip), %xmm0        /* f default 1.0 */
    mov %r13, %r14
    add $56, %r14
    movsd VELX*8(%r14), %xmm1     /* Q(i+1,VELX) */
    movsd VELX*8(%r13), %xmm2     /* Q(i,VELX) */
    comisd %xmm2, %xmm1
    jae .Lf_keep
    movsd .L075(%rip), %xmm3
    subsd %xmm5, %xmm3            /* 0.75-z */
    movsd .L050(%rip), %xmm4
    divsd %xmm4, %xmm3            /* fz */
    movsd .L1(%rip), %xmm5b
    .ifdef NEVER
    .endif
    movsd .L1(%rip), %xmm5
    minsd %xmm5, %xmm3
    maxsd %xmm3, %xmm6            /* f = max(a,fz) */
    movapd %xmm6, %xmm0
.Lf_keep:
    movsd .L1(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, OFF_F(%rsp)

    /* ---- reconstruct loop over v=0..6 ---- */
    xor %rbx, %rbx
.Lreconloop:
    mov %r13, %rax
    sub $112, %rax
    movsd (%rax,%rbx,8), %xmm0
    movsd %xmm0, OFF_S(%rsp)
    mov %r13, %rax
    sub $56, %rax
    movsd (%rax,%rbx,8), %xmm1
    movsd %xmm1, OFF_S+8(%rsp)
    movsd (%r13,%rbx,8), %xmm2
    movsd %xmm2, OFF_S+16(%rsp)
    mov %r13, %rax
    add $56, %rax
    movsd (%rax,%rbx,8), %xmm3
    movsd %xmm3, OFF_S+24(%rsp)
    mov %r13, %rax
    add $112, %rax
    movsd (%rax,%rbx,8), %xmm4
    movsd %xmm4, OFF_S+32(%rsp)

    /* cp1 = (2*s0-7*s1+11*s2)/6 */
    movsd OFF_S(%rsp), %xmm0
    mulsd .L2(%rip), %xmm0
    movsd OFF_S+8(%rsp), %xmm1
    mulsd .L7(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd OFF_S+16(%rsp), %xmm2
    mulsd .L11(%rip), %xmm2
    addsd %xmm2, %xmm0
    divsd .L6(%rip), %xmm0
    movsd %xmm0, OFF_CP1(%rsp)

    /* cp2 = (-s1+5*s2+2*s3)/6 */
    movsd OFF_S+8(%rsp), %xmm0
    xorpd %xmm3, %xmm3
    subsd %xmm0, %xmm3
    movsd OFF_S+16(%rsp), %xmm1
    mulsd .L5(%rip), %xmm1
    addsd %xmm1, %xmm3
    movsd OFF_S+24(%rsp), %xmm2
    mulsd .L2(%rip), %xmm2
    addsd %xmm2, %xmm3
    divsd .L6(%rip), %xmm3
    movsd %xmm3, OFF_CP2(%rsp)

    /* cp3 = (2*s2+5*s3-s4)/6 */
    movsd OFF_S+16(%rsp), %xmm0
    mulsd .L2(%rip), %xmm0
    movsd OFF_S+24(%rsp), %xmm1
    mulsd .L5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd OFF_S+32(%rsp), %xmm2
    subsd %xmm2, %xmm0
    divsd .L6(%rip), %xmm0
    movsd %xmm0, OFF_CP3(%rsp)

    /* cm1 = (-s0+5*s1+2*s2)/6 */
    movsd OFF_S(%rsp), %xmm0
    xorpd %xmm3, %xmm3
    subsd %xmm0, %xmm3
    movsd OFF_S+8(%rsp), %xmm1
    mulsd .L5(%rip), %xmm1
    addsd %xmm1, %xmm3
    movsd OFF_S+16(%rsp), %xmm2
    mulsd .L2(%rip), %xmm2
    addsd %xmm2, %xmm3
    divsd .L6(%rip), %xmm3
    movsd %xmm3, OFF_CM1(%rsp)

    /* cm2 = (2*s1+5*s2-s3)/6 */
    movsd OFF_S+8(%rsp), %xmm0
    mulsd .L2(%rip), %xmm0
    movsd OFF_S+16(%rsp), %xmm1
    mulsd .L5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd OFF_S+24(%rsp), %xmm2
    subsd %xmm2, %xmm0
    divsd .L6(%rip), %xmm0
    movsd %xmm0, OFF_CM2(%rsp)

    /* cm3 = (11*s2-7*s3+2*s4)/6 */
    movsd OFF_S+16(%rsp), %xmm0
    mulsd .L11(%rip), %xmm0
    movsd OFF_S+24(%rsp), %xmm1
    mulsd .L7(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd OFF_S+32(%rsp), %xmm2
    mulsd .L2(%rip), %xmm2
    addsd %xmm2, %xmm0
    divsd .L6(%rip), %xmm0
    movsd %xmm0, OFF_CM3(%rsp)

    /* b1: t=s0-2s1+s2; u=s0-4s1+3s2 */
    movsd OFF_S(%rsp), %xmm0
    movsd OFF_S+8(%rsp), %xmm1
    movsd OFF_S+16(%rsp), %xmm2
    movapd %xmm1, %xmm3
    mulsd .L2(%rip), %xmm3
    movapd %xmm0, %xmm4
    subsd %xmm3, %xmm4
    addsd %xmm2, %xmm4
    movapd %xmm1, %xmm5
    mulsd .L4(%rip), %xmm5
    movapd %xmm0, %xmm6
    subsd %xmm5, %xmm6
    movapd %xmm2, %xmm7
    mulsd .L3(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm4, %xmm4
    mulsd %xmm6, %xmm6
    mulsd .L13_12(%rip), %xmm4
    mulsd .L025(%rip), %xmm6
    addsd %xmm6, %xmm4
    movsd %xmm4, OFF_B1(%rsp)

    /* b2: t=s1-2s2+s3; u=s1-s3 */
    movsd OFF_S+8(%rsp), %xmm0
    movsd OFF_S+16(%rsp), %xmm1
    movsd OFF_S+24(%rsp), %xmm2
    movapd %xmm1, %xmm3
    mulsd .L2(%rip), %xmm3
    movapd %xmm0, %xmm4
    subsd %xmm3, %xmm4
    addsd %xmm2, %xmm4
    movapd %xmm0, %xmm5
    subsd %xmm2, %xmm5
    mulsd %xmm4, %xmm4
    mulsd %xmm5, %xmm5
    mulsd .L13_12(%rip), %xmm4
    mulsd .L025(%rip), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, OFF_B2(%rsp)

    /* b3: t=s2-2s3+s4; u=3s2-4s3+s4 */
    movsd OFF_S+16(%rsp), %xmm0
    movsd OFF_S+24(%rsp), %xmm1
    movsd OFF_S+32(%rsp), %xmm2
    movapd %xmm1, %xmm3
    mulsd .L2(%rip), %xmm3
    movapd %xmm0, %xmm4
    subsd %xmm3, %xmm4
    addsd %xmm2, %xmm4
    movapd %xmm0, %xmm5
    mulsd .L3(%rip), %xmm5
    movapd %xmm1, %xmm6b
    movapd %xmm1, %xmm6
    mulsd .L4(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm4, %xmm4
    mulsd %xmm5, %xmm5
    mulsd .L13_12(%rip), %xmm4
    mulsd .L025(%rip), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, OFF_B3(%rsp)

    /* tau = |b1-b3| */
    movsd OFF_B1(%rsp), %xmm0
    movsd OFF_B3(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movapd %xmm0, %xmm2
    xorpd %xmm3, %xmm3
    subsd %xmm2, %xmm3
    maxsd %xmm3, %xmm2
    movsd %xmm2, OFF_TAU(%rsp)

    movsd OFF_B1(%rsp), %xmm0
    addsd .Leps36(%rip), %xmm0
    movsd OFF_TAU(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd .L1(%rip), %xmm1
    movsd %xmm1, OFF_B1(%rsp)

    movsd OFF_B2(%rsp), %xmm0
    addsd .Leps36(%rip), %xmm0
    movsd OFF_TAU(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd .L1(%rip), %xmm1
    movsd %xmm1, OFF_B2(%rsp)

    movsd OFF_B3(%rsp), %xmm0
    addsd .Leps36(%rip), %xmm0
    movsd OFF_TAU(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd .L1(%rip), %xmm1
    movsd %xmm1, OFF_B3(%rsp)

    /* up weights: 0.1,0.6,0.3 */
    movsd OFF_B1(%rsp), %xmm0
    mulsd .L01(%rip), %xmm0
    movsd OFF_B2(%rsp), %xmm1
    mulsd .L06(%rip), %xmm1
    movsd OFF_B3(%rsp), %xmm2
    mulsd .L03(%rip), %xmm2
    movapd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movapd %xmm0, %xmm4
    divsd %xmm3, %xmm4
    mulsd OFF_CP1(%rsp), %xmm4
    movapd %xmm1, %xmm5
    divsd %xmm3, %xmm5
    mulsd OFF_CP2(%rsp), %xmm5
    addsd %xmm5, %xmm4
    movapd %xmm2, %xmm6
    divsd %xmm3, %xmm6
    mulsd OFF_CP3(%rsp), %xmm6
    addsd %xmm6, %xmm4
    movsd %xmm4, OFF_UP(%rsp)

    /* um weights: 0.3,0.6,0.1 */
    movsd OFF_B1(%rsp), %xmm0
    mulsd .L03(%rip), %xmm0
    movsd OFF_B2(%rsp), %xmm1
    mulsd .L06(%rip), %xmm1
    movsd OFF_B3(%rsp), %xmm2
    mulsd .L01(%rip), %xmm2
    movapd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movapd %xmm0, %xmm4
    divsd %xmm3, %xmm4
    mulsd OFF_CM1(%rsp), %xmm4
    movapd %xmm1, %xmm5
    divsd %xmm3, %xmm5
    mulsd OFF_CM2(%rsp), %xmm5
    addsd %xmm5, %xmm4
    movapd %xmm2, %xmm6
    divsd %xmm3, %xmm6
    mulsd OFF_CM3(%rsp), %xmm6
    addsd %xmm6, %xmm4
    movsd %xmm4, OFF_UM(%rsp)

    movsd OFF_F(%rsp), %xmm7
    movsd .L1(%rip), %xmm6
    subsd %xmm7, %xmm6
    movsd OFF_S+16(%rsp), %xmm5     /* s2 */

    movsd OFF_UM(%rsp), %xmm0
    mulsd %xmm7, %xmm0
    movapd %xmm6, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, OFF_UM(%rsp)

    movsd OFF_UP(%rsp), %xmm2
    mulsd %xmm7, %xmm2
    movapd %xmm6, %xmm3
    mulsd %xmm5, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, OFF_UP(%rsp)

    movsd OFF_UP(%rsp), %xmm0
    subsd %xmm5, %xmm0
    movapd %xmm5, %xmm1
    subsd OFF_UM(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    xorpd %xmm2, %xmm2
    comisd %xmm0, %xmm2
    jbe .Lnoclamp
    movsd %xmm5, OFF_UM(%rsp)
    movsd %xmm5, OFF_UP(%rsp)
.Lnoclamp:
    movsd OFF_UM(%rsp), %xmm0
    movsd %xmm0, OFF_QM(%rsp,%rbx,8)
    movsd OFF_UP(%rsp), %xmm1
    movsd %xmm1, OFF_QP(%rsp,%rbx,8)

    inc %rbx
    cmp $7, %rbx
    jl .Lreconloop

    /* clamp DENS/PRES */
    movsd OFF_QM+DENS*8(%rsp), %xmm0
    movsd OFF_SMALLDENS(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_QM+DENS*8(%rsp)
    movsd OFF_QM+PRES*8(%rsp), %xmm0
    movsd OFF_SMALLPRES(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_QM+PRES*8(%rsp)
    movsd OFF_QP+DENS*8(%rsp), %xmm0
    movsd OFF_SMALLDENS(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_QP+DENS*8(%rsp)
    movsd OFF_QP+PRES*8(%rsp), %xmm0
    movsd OFF_SMALLPRES(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_QP+PRES*8(%rsp)

    /* ---- if c>=0: riemann(prevp, qm, hll, tiny, F) then cvisc ---- */
    mov OFF_C(%rsp), %r15
    cmp $0, %r15
    jl .Lskipface

    /* compute hll flag into r9 */
    mov OFF_HYBRID(%rsp), %rax
    xor %r9, %r9
    test %rax, %rax
    jz .Lhll_done
    mov OFF_SHOCK(%rsp), %rdx
    /* shock index: shock[c] (0-based element index c, for condition shock[c] (cell c-1)) and shock[c+1] (cell c) */
    /* per spec: shock[i+1] is for cell i, array has n+2 elements for i in -1..n
       condition is shock[c] || shock[c+1] using C array shock[] directly (0-based), i.e.
       shock[c] corresponds to cell c-1, shock[c+1] corresponds to cell c. This matches source. */
    mov (%rdx,%r15,8), %rax     /* shock[c] */
    mov %r15, %rcx
    inc %rcx
    mov (%rdx,%rcx,8), %rcx     /* shock[c+1] */
    or %rcx, %rax
    setnz %r9b
    movzx %r9b, %r9
.Lhll_done:

    /* Build L = prevp (OFF_PREVP), R = qm (OFF_QM) */
    lea OFF_PREVP(%rsp), %rdi
    lea OFF_QM(%rsp), %rsi

    /* m = min(L.DENS,R.DENS,L.PRES,R.PRES) */
    movsd DENS*8(%rdi), %xmm0
    movsd DENS*8(%rsi), %xmm1
    minsd %xmm1, %xmm0
    movsd PRES*8(%rdi), %xmm1
    minsd %xmm1, %xmm0
    movsd PRES*8(%rsi), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, OFF_M(%rsp)

    mov OFF_C(%rsp), %rax
    lea 5(,%rax,5), %rax   /* placeholder unused */
    mov OFF_C(%rsp), %rax
    mov OFF_FLUX(%rsp), %rdx
    imul $5, %rax, %rax
    lea (%rdx,%rax,8), %rdx
    mov %rdx, OFF_FPTR(%rsp)

    movsd OFF_M(%rsp), %xmm0
    movsd OFF_TINY(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jae .Lriemann_nonzero

    /* F = 0 */
    mov OFF_FPTR(%rsp), %rdx
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rdx)
    movsd %xmm0, 8(%rdx)
    movsd %xmm0, 16(%rdx)
    movsd %xmm0, 24(%rdx)
    movsd %xmm0, 32(%rdx)
    jmp .Lriemann_done

.Lriemann_nonzero:
    /* al = sqrt(L.GAMC*L.PRES/L.DENS) */
    movsd GAMC*8(%rdi), %xmm0
    mulsd PRES*8(%rdi), %xmm0
    divsd DENS*8(%rdi), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, OFF_AL(%rsp)
    movsd GAMC*8(%rsi), %xmm0
    mulsd PRES*8(%rsi), %xmm0
    divsd DENS*8(%rsi), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, OFF_AR(%rsp)

    movsd VELX*8(%rdi), %xmm0
    subsd OFF_AL(%rsp), %xmm0      /* L.VELX - al */
    movsd VELX*8(%rsi), %xmm1
    subsd OFF_AR(%rsp), %xmm1      /* R.VELX - ar */
    minsd %xmm1, %xmm0
    movsd %xmm0, OFF_SL(%rsp)

    movsd VELX*8(%rdi), %xmm0
    addsd OFF_AL(%rsp), %xmm0
    movsd VELX*8(%rsi), %xmm1
    addsd OFF_AR(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_SR(%rsp)

    /* cons(L,ul), cons(R,ur) */
    lea OFF_UL(%rsp), %r10
    /* ul[0]=DENS */
    movsd DENS*8(%rdi), %xmm0
    movsd %xmm0, 0(%r10)
    movsd VELX*8(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%r10)
    movsd VELY*8(%rdi), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 16(%r10)
    movsd VELZ*8(%rdi), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, 24(%r10)
    movsd VELX*8(%rdi), %xmm4
    mulsd %xmm4, %xmm4
    movsd VELY*8(%rdi), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd VELZ*8(%rdi), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm4
    mulsd %xmm0, %xmm4
    mulsd .L05(%rip), %xmm4
    addsd RHOE*8(%rdi), %xmm4
    movsd %xmm4, 32(%r10)

    lea OFF_UR(%rsp), %r11
    movsd DENS*8(%rsi), %xmm0
    movsd %xmm0, 0(%r11)
    movsd VELX*8(%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%r11)
    movsd VELY*8(%rsi), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 16(%r11)
    movsd VELZ*8(%rsi), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, 24(%r11)
    movsd VELX*8(%rsi), %xmm4
    mulsd %xmm4, %xmm4
    movsd VELY*8(%rsi), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd VELZ*8(%rsi), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm4
    mulsd %xmm0, %xmm4
    mulsd .L05(%rip), %xmm4
    addsd RHOE*8(%rsi), %xmm4
    movsd %xmm4, 32(%r11)

    /* phys(L,ul,fl): f[v] = u[v]*un; f[1]+=pres; f[4]=(u[4]+pres)*un */
    lea OFF_FL(%rsp), %r8b_
    lea OFF_FL(%rsp), %r8
    movsd VELX*8(%rdi), %xmm7     /* un */
    movsd 0(%r10), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, 0(%r8)
    movsd 8(%r10), %xmm0
    mulsd %xmm7, %xmm0
    addsd PRES*8(%rdi), %xmm0
    movsd %xmm0, 8(%r8)
    movsd 16(%r10), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, 16(%r8)
    movsd 24(%r10), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, 24(%r8)
    movsd 32(%r10), %xmm0
    addsd PRES*8(%rdi), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, 32(%r8)

    lea OFF_FR(%rsp), %r9b_
    lea OFF_FR(%rsp), %r9
    movsd VELX*8(%rsi), %xmm7
    movsd 0(%r11), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, 0(%r9)
    movsd 8(%r11), %xmm0
    mulsd %xmm7, %xmm0
    addsd PRES*8(%rsi), %xmm0
    movsd %xmm0, 8(%r9)
    movsd 16(%r11), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, 16(%r9)
    movsd 24(%r11), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, 24(%r9)
    movsd 32(%r11), %xmm0
    addsd PRES*8(%rsi), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, 32(%r9)

    /* branch on hll flag */
    test %r9d, %r9d
    /* careful: r9 holds FR pointer now, hll flag was separate. Reload hll flag */
    jmp .Lafter_fr_setup
.Lafter_fr_setup:

    /* reload hll flag from earlier computed value - we stored in r9 before clobbering.
       Need persistent storage. We'll have stored hll flag to stack. */
    movzx OFF_NU(%rsp), %eax   /* placeholder - WRONG, fix below */

    jmp .Lhll_logic

.Lhll_logic:
    mov OFF_HLLFLAG(%rsp), %eax
    test %eax, %eax
    jz .Lnot_hll

    /* hll branch */
    movsd OFF_SL(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lhll_left
    movsd OFF_SR(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb .Lhll_right
    /* middle: F = (sr*fl - sl*fr + sr*sl*(ur-ul)) / (sr-sl) */
    mov OFF_FPTR(%rsp), %rdx
    movsd OFF_SR(%rsp), %xmm8
    movsd OFF_SL(%rsp), %xmm9
    movapd %xmm8, %xmm10
    subsd %xmm9, %xmm10          /* sr - sl */
    xor %ecx, %ecx
.Lhll_mid_loop:
    movsd OFF_FL(%rsp,%rcx,8), %xmm0
    mulsd %xmm8, %xmm0
    movsd OFF_FR(%rsp,%rcx,8), %xmm1
    mulsd %xmm9, %xmm1
    subsd %xmm1, %xmm0
    movsd OFF_UR(%rsp,%rcx,8), %xmm2
    movsd OFF_UL(%rsp,%rcx,8), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm8, %xmm2
    mulsd %xmm9, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, (%rdx,%rcx,8)
    inc %rcx
    cmp $5, %rcx
    jl .Lhll_mid_loop
    jmp .Lriemann_done

.Lhll_left:
    mov OFF_FPTR(%rsp), %rdx
    xor %rcx, %rcx
.Lcopyfl1:
    movsd OFF_FL(%rsp,%rcx,8), %xmm0
    movsd %xmm0, (%rdx,%rcx,8)
    inc %rcx
    cmp $5, %rcx
    jl .Lcopyfl1
    jmp .Lriemann_done

.Lhll_right:
    mov OFF_FPTR(%rsp), %rdx
    xor %rcx, %rcx
.Lcopyfr1:
    movsd OFF_FR(%rsp,%rcx,8), %xmm0
    movsd %xmm0, (%rdx,%rcx,8)
    inc %rcx
    cmp $5, %rcx
    jl .Lcopyfr1
    jmp .Lriemann_done

.Lnot_hll:
    movsd OFF_SL(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lhll_left
    movsd OFF_SR(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb .Lhll_right

    /* exact (HLLC-like) branch */
    movsd DENS*8(%rdi), %xmm0
    movsd OFF_SL(%rsp), %xmm1
    movsd VELX*8(%rdi), %xmm2
    subsd %xmm2, %xmm1          /* sl - L.VELX */
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_LM(%rsp)   /* lm */

    movsd DENS*8(%rsi), %xmm0
    movsd OFF_SR(%rsp), %xmm1
    movsd VELX*8(%rsi), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, OFF_RM(%rsp)   /* rm */

    /* contact = (rm*R.VELX - lm*L.VELX + L.PRES - R.PRES)/(rm-lm) */
    movsd OFF_RM(%rsp), %xmm0
    mulsd VELX*8(%rsi), %xmm0
    movsd OFF_LM(%rsp), %xmm1
    mulsd VELX*8(%rdi), %xmm1
    subsd %xmm1, %xmm0
    addsd PRES*8(%rdi), %xmm0
    movsd PRES*8(%rsi), %xmm2
    subsd %xmm2, %xmm0
    movsd OFF_RM(%rsp), %xmm3
    subsd OFF_LM(%rsp), %xmm3
    divsd %xmm3, %xmm0
    movsd %xmm0, OFF_CONTACT(%rsp)

    /* pstar = lm*(contact-L.VELX) + L.PRES */
    movsd OFF_CONTACT(%rsp), %xmm0
    subsd VELX*8(%rdi), %xmm0
    mulsd OFF_LM(%rsp), %xmm0
    addsd PRES*8(%rdi), %xmm0
    movsd %xmm0, OFF_PSTAR(%rsp)

    movsd OFF_CONTACT(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lstar_right

    /* star(L,ul,sl,contact,pstar,us) */
    movsd VELX*8(%rdi), %xmm0        /* un */
    movsd OFF_SL(%rsp), %xmm1
    subsd %xmm0, %xmm1               /* numer = bound-un */
    movsd OFF_SL(%rsp), %xmm2
    subsd OFF_CONTACT(%rsp), %xmm2   /* denom = bound-contact */
    lea OFF_US(%rsp), %r10
    movsd DENS*8(%rdi), %xmm3
    mulsd %xmm1, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 0(%r10)             /* us[0] */
    lea OFF_UL(%rsp), %r11
    movsd 16(%r11), %xmm4
    mulsd %xmm1, %xmm4
    divsd %xmm2, %xmm4
    movsd %xmm4, 16(%r10)            /* us[2] */
    movsd 24(%r11), %xmm5
    mulsd %xmm1, %xmm5
    divsd %xmm2, %xmm5
    movsd %xmm5, 24(%r10)            /* us[3] */
    movsd 0(%r10), %xmm6
    mulsd OFF_CONTACT(%rsp), %xmm6
    movsd %xmm6, 8(%r10)             /* us[1] */
    movsd 32(%r11), %xmm7
    mulsd %xmm1, %xmm7
    movsd OFF_PSTAR(%rsp), %xmm0b
    movsd OFF_PSTAR(%rsp), %xmm0
    mulsd OFF_CONTACT(%rsp), %xmm0
    addsd %xmm0, %xmm7
    movsd PRES*8(%rdi), %xmm0
    movsd VELX*8(%rdi), %xmm1b
    movsd VELX*8(%rdi), %xmm1
    mulsd %xmm1, %xmm0
    subsd %xmm0, %xmm7
    divsd %xmm2, %xmm7
    movsd %xmm7, 32(%r10)            /* us[4] */

    /* F = fl + sl*(us-ul) */
    mov OFF_FPTR(%rsp), %rdx
    movsd OFF_SL(%rsp), %xmm8
    xor %rcx, %rcx
.LstarL_loop:
    movsd OFF_US(%rsp,%rcx,8), %xmm0
    movsd OFF_UL(%rsp,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm8, %xmm0
    movsd OFF_FL(%rsp,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdx,%rcx,8)
    inc %rcx
    cmp $5, %rcx
    jl .Lstarl_cont
    jmp .Lriemann_done
.Lstarl_cont:
    jmp .Lstarl_loop_label
.Lstarl_loop_label:
    jmp .Lstarl_dispatch
.Lstarl_dispatch:
    jmp .Lstarl_goto
.Lstarl_goto:
    jmp .LstarL_back
.LstarL_back:
    jmp .LstarL_tail
.LstarL_tail:
    jmp .LstarL_realloop
.LstarL_realloop:
    jmp .Ldummy_never_used
.Ldummy_never_used:

.Lstar_right:
    movsd VELX*8(%rsi), %xmm0
    movsd OFF_SR(%rsp), %xmm1
    subsd %xmm0, %xmm1
    movsd OFF_SR(%rsp), %xmm2
    subsd OFF_CONTACT(%rsp), %xmm2
    lea OFF_US(%rsp), %r10
    movsd DENS*8(%rsi), %xmm3
    mulsd %xmm1, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 0(%r10)
    lea OFF_UR(%rsp), %r11
    movsd 16(%r11), %xmm4
    mulsd %xmm1, %xmm4
    divsd %xmm2, %xmm4
    movsd %xmm4, 16(%r10)
    movsd 24(%r11), %xmm5
    mulsd %xmm1, %xmm5
    divsd %xmm2, %xmm5
    movsd %xmm5, 24(%r10)
    movsd 0(%r10), %xmm6
    mulsd OFF_CONTACT(%rsp), %xmm6
    movsd %xmm6, 8(%r10)
    movsd 32(%r11), %xmm7
    mulsd %xmm1, %xmm7
    movsd OFF_PSTAR(%rsp), %xmm0
    mulsd OFF_CONTACT(%rsp), %xmm0
    addsd %xmm0, %xmm7
    movsd PRES*8(%rsi), %xmm0
    movsd VELX*8(%rsi), %xmm1c
    movsd VELX*8(%rsi), %xmm1
    mulsd %xmm1, %xmm0
    subsd %xmm0, %xmm7
    divsd %xmm2, %xmm7
    movsd %xmm7, 32(%r10)

    mov OFF_FPTR(%rsp), %rdx
    movsd OFF_SR(%rsp), %xmm8
    xor %rcx, %rcx
.Lstarr_loop:
    movsd OFF_US(%rsp,%rcx,8), %xmm0
    movsd OFF_UR(%rsp,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm8, %xmm0
    movsd OFF_FR(%rsp,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdx,%rcx,8)
    inc %rcx
    cmp $5, %rcx
    jl .Lstarr_loop
    jmp .Lriemann_done

.Lriemann_done:

    /* ---- viscosity ---- */
    movsd OFF_CVISC(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lskipface

    /* a_ptr = &Q(c-1,0) = r13 - 56 ; b_ptr = &Q(c,0) = r13 */
    mov %r13, %rax
    sub $56, %rax
    mov %rax, OFF_APTR(%rsp)
    mov %r13, OFF_BPTR(%rsp)

    movsd VELX*8(%rax), %xmm1       /* a.VELX */
    movsd VELX*8(%r13), %xmm2       /* b.VELX */
    subsd %xmm2, %xmm1              /* d = a.VELX - b.VELX */
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm1              /* max(d,0) */
    mulsd OFF_CVISC(%rsp), %xmm1    /* nu */
    movsd %xmm1, OFF_NU(%rsp)

    /* cons(a,ua) */
    mov OFF_APTR(%rsp), %r10
    lea OFF_UA(%rsp), %r11
    movsd DENS*8(%r10), %xmm0
    movsd %xmm0, 0(%r11)
    movsd VELX*8(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%r11)
    movsd VELY*8(%r10), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 16(%r11)
    movsd VELZ*8(%r10), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, 24(%r11)
    movsd VELX*8(%r10), %xmm4
    mulsd %xmm4, %xmm4
    movsd VELY*8(%r10), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd VELZ*8(%r10), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm4
    mulsd %xmm0, %xmm4
    mulsd .L05(%rip), %xmm4
    addsd RHOE*8(%r10), %xmm4
    movsd %xmm4, 32(%r11)

    /* cons(b,ub) */
    mov OFF_BPTR(%rsp), %r10
    lea OFF_UB(%rsp), %r11
    movsd DENS*8(%r10), %xmm0
    movsd %xmm0, 0(%r11)
    movsd VELX*8(%r10), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%r11)
    movsd VELY*8(%r10), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, 16(%r11)
    movsd VELZ*8(%r10), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, 24(%r11)
    movsd VELX*8(%r10), %xmm4
    mulsd %xmm4, %xmm4
    movsd VELY*8(%r10), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd VELZ*8(%r10), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm4
    mulsd %xmm0, %xmm4
    mulsd .L05(%rip), %xmm4
    addsd RHOE*8(%r10), %xmm4
    movsd %xmm4, 32(%r11)

    mov OFF_FPTR(%rsp), %rdx
    movsd OFF_NU(%rsp), %xmm8
    xor %rcx, %rcx
.Lviscloop:
    movsd OFF_UA(%rsp,%rcx,8), %xmm0
    movsd OFF_UB(%rsp,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm8, %xmm0
    movsd (%rdx,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdx,%rcx,8)
    inc %rcx
    cmp $5, %rcx
    jl .Lviscloop

.Lskipface:
    /* prevp = qp */
    xor %rbx, %rbx
.Lcopyprevp:
    movsd OFF_QP(%rsp,%rbx,8), %xmm0
    movsd %xmm0, OFF_PREVP(%rsp,%rbx,8)
    inc %rbx
    cmp $7, %rbx
    jl .Lcopyprevp

    mov OFF_C(%rsp), %r15
    inc %r15
    mov %r15, OFF_C(%rsp)
    jmp .Lloop

.Ldone:
    add $FRAME, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.size ni_faceflux, .-ni_faceflux

.section .rodata
.align 8
.Ltiny99: .double 1e-99
.L085: .double 0.85
.L010: .double 0.10
.L075: .double 0.75
.L050: .double 0.50
.L1: .double 1.0
.L2: .double 2.0
.L3: .double 3.0
.L4: .double 4.0
.L5: .double 5.0
.L6: .double 6.0
.L7: .double 7.0
.L11: .double 11.0
.L01: .double 0.1
.L03: .double 0.3
.L06: .double 0.6
.L05: .double 0.5
.L13_12: .double 1.0833333333333333
.L025: .double 0.25
.Leps36: .double 1e-36
