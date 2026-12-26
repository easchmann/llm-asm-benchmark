/* spark_riemann: HLLC/HLLE Riemann solver
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux)
 *
 * SysV AMD64: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
 */

    .text
    .globl spark_riemann
    .type spark_riemann, @function

spark_riemann:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %r9              /* save flux (odd number of pushes so far: align) */
    sub  $512, %rsp        /* local scratch frame, 16-byte aligned (512 is mult of 16) */
    movq %rsp, %rbp         /* rbp = base of scratch frame, fixed for whole function */

    /* Save tiny somewhere safe above the frame but below... use a local slot */
    movsd %xmm0, 504(%rbp)  /* reuse slot 504 permanently for tiny (not used elsewhere simultaneously) */

    movq %rdi, %r10          /* n */
    movq %rsi, %r11          /* qm */
    movq %rdx, %r12          /* qp */
    movq %rcx, %r13          /* shock */
    movq %r8,  %r14          /* hybrid */
    movq 0(%rsp), %rax        /* nothing, placeholder removed below */

    /* retrieve flux ptr from saved slot: it's at rsp+512 (just above frame) */
    movq 512(%rsp), %r15

    xorq %rbx, %rbx          /* f = 0 */

    /*
       Scratch frame layout (relative to %rbp), 512 bytes total:
        0   rhoL      8   uL       16  vL       24  wL
        32  pL        40  gammaL   48  epsL
        56  rhoR      64  uR       72  vR       80  wR
        88  pR        96  gammaR   104 epsR
        112 cL        120 cR
        128 SL        136 SR
        144 EL        152 ER
        160 qstar     168 numerator(tmp)
        176 pstar     184 NL
        192 NR        200 DL
        208 DR
        224 FL0..4  (224,232,240,248,256)
        264 FR0..4  (264,272,280,288,296)
        304 UL0..4  (304,312,320,328,336)
        344 UR0..4  (344,352,360,368,376)
        384 UsL0..4 (384,392,400,408,416)
        424 UsR0..4 (424,432,440,448,456)
        464 result0..4 (464,472,480,488,496)
        504 tiny (reused slot, loaded once per iteration from here but never
                   overwritten during the body before being read -- careful:
                   we read it early each iteration before any writes to 504)
       Total 512 bytes.
    */

.Lface_loop:
    cmpq %r10, %rbx
    jg .Ldone

    /* Left state L: cell f-1, qp array, index (f-1)+1 = f  -> base (7*f)*8 */
    /* Right state R: cell f, qm array, index f+1 -> base (7*(f+1))*8 */

    movq %rbx, %rax
    imulq $7, %rax
    leaq (%r12,%rax,8), %r8     /* L base = qp + 7*f */

    movq %rbx, %rax
    addq $1, %rax
    imulq $7, %rax
    leaq (%r11,%rax,8), %r9     /* R base = qm + 7*(f+1) */

    /* Load tiny into xmm15 BEFORE we do anything else (slot 504 still holds it) */
    movsd 504(%rbp), %xmm15

    /* Load L fields into frame */
    movsd 0(%r8), %xmm0
    movsd %xmm0, 0(%rbp)     /* rhoL */
    movsd 8(%r8), %xmm0
    movsd %xmm0, 8(%rbp)     /* uL */
    movsd 16(%r8), %xmm0
    movsd %xmm0, 16(%rbp)    /* vL */
    movsd 24(%r8), %xmm0
    movsd %xmm0, 24(%rbp)    /* wL */
    movsd 32(%r8), %xmm0
    movsd %xmm0, 32(%rbp)    /* pL */
    movsd 40(%r8), %xmm0
    movsd %xmm0, 40(%rbp)    /* gammaL */
    movsd 48(%r8), %xmm0
    movsd %xmm0, 48(%rbp)    /* epsL */

    /* Load R fields into frame */
    movsd 0(%r9), %xmm0
    movsd %xmm0, 56(%rbp)    /* rhoR */
    movsd 8(%r9), %xmm0
    movsd %xmm0, 64(%rbp)    /* uR */
    movsd 16(%r9), %xmm0
    movsd %xmm0, 72(%rbp)    /* vR */
    movsd 24(%r9), %xmm0
    movsd %xmm0, 80(%rbp)    /* wR */
    movsd 32(%r9), %xmm0
    movsd %xmm0, 88(%rbp)    /* pR */
    movsd 40(%r9), %xmm0
    movsd %xmm0, 96(%rbp)    /* gammaR */
    movsd 48(%r9), %xmm0
    movsd %xmm0, 104(%rbp)   /* epsR */

    /* Validity check:
       invalid if (0<rho<tiny) or (0<p<tiny) for either side */
    xorl %eax, %eax

    xorpd %xmm7, %xmm7
    movsd 0(%rbp), %xmm0
    comisd %xmm7, %xmm0
    jbe 1f
    comisd %xmm0, %xmm15
    jbe 1f
    movl $1, %eax
1:
    movsd 32(%rbp), %xmm0
    comisd %xmm7, %xmm0
    jbe 2f
    comisd %xmm0, %xmm15
    jbe 2f
    movl $1, %eax
2:
    movsd 56(%rbp), %xmm0
    comisd %xmm7, %xmm0
    jbe 3f
    comisd %xmm0, %xmm15
    jbe 3f
    movl $1, %eax
3:
    movsd 88(%rbp), %xmm0
    comisd %xmm7, %xmm0
    jbe 4f
    comisd %xmm0, %xmm15
    jbe 4f
    movl $1, %eax
4:
    testl %eax, %eax
    jnz .Lzero_flux

    /* cL = sqrt(gammaL*pL/rhoL) */
    movsd 40(%rbp), %xmm0
    mulsd 32(%rbp), %xmm0
    divsd 0(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%rbp)   /* cL */

    /* cR = sqrt(gammaR*pR/rhoR) */
    movsd 96(%rbp), %xmm0
    mulsd 88(%rbp), %xmm0
    divsd 56(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rbp)   /* cR */

    /* SL = min(uL-cL, uR-cR) */
    movsd 8(%rbp), %xmm0
    subsd 112(%rbp), %xmm0   /* uL-cL */
    movsd 64(%rbp), %xmm1
    subsd 120(%rbp), %xmm1   /* uR-cR */
    movsd %xmm0, %xmm2
    minsd %xmm1, %xmm2
    movsd %xmm2, 128(%rbp)   /* SL */

    /* SR = max(uL+cL, uR+cR) */
    movsd 8(%rbp), %xmm0
    addsd 112(%rbp), %xmm0
    movsd 64(%rbp), %xmm1
    addsd 120(%rbp), %xmm1
    movsd %xmm0, %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, 136(%rbp)   /* SR */

    /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + epsL */
    movsd 8(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 0(%rbp), %xmm0
    mulsd .Lhalf(%rip), %xmm0
    addsd 48(%rbp), %xmm0
    movsd %xmm0, 144(%rbp)   /* EL */

    /* ER = 0.5*rhoR*(uR^2+vR^2+wR^2) + epsR */
    movsd 64(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 72(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 80(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 56(%rbp), %xmm0
    mulsd .Lhalf(%rip), %xmm0
    addsd 104(%rbp), %xmm0
    movsd %xmm0, 152(%rbp)   /* ER */

    /* q* numerator and denominator */
    movsd 136(%rbp), %xmm0
    subsd 64(%rbp), %xmm0      /* SR-uR */
    mulsd 64(%rbp), %xmm0      /* uR*(SR-uR) */
    mulsd 56(%rbp), %xmm0      /* rhoR*uR*(SR-uR) */

    movsd 128(%rbp), %xmm1
    subsd 8(%rbp), %xmm1       /* SL-uL */
    mulsd 8(%rbp), %xmm1       /* uL*(SL-uL) */
    mulsd 0(%rbp), %xmm1       /* rhoL*uL*(SL-uL) */

    subsd %xmm1, %xmm0
    addsd 32(%rbp), %xmm0      /* + pL */
    subsd 88(%rbp), %xmm0      /* - pR */
    movsd %xmm0, 168(%rbp)     /* numerator */

    movsd 136(%rbp), %xmm0
    subsd 64(%rbp), %xmm0      /* SR-uR */
    mulsd 56(%rbp), %xmm0      /* rhoR*(SR-uR) */
    movsd 128(%rbp), %xmm1
    subsd 8(%rbp), %xmm1       /* SL-uL */
    mulsd 0(%rbp), %xmm1       /* rhoL*(SL-uL) */
    subsd %xmm1, %xmm0         /* denominator */
    movsd 168(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 160(%rbp)     /* qstar */

    /* NL = SL - uL */
    movsd 128(%rbp), %xmm0
    subsd 8(%rbp), %xmm0
    movsd %xmm0, 184(%rbp)     /* NL */

    /* p* = rhoL*NL*(qstar-uL) + pL */
    movsd 160(%rbp), %xmm1
    subsd 8(%rbp), %xmm1       /* qstar-uL */
    mulsd %xmm0, %xmm1         /* NL*(qstar-uL) */
    mulsd 0(%rbp), %xmm1       /* rhoL*NL*(qstar-uL) */
    addsd 32(%rbp), %xmm1      /* + pL */
    movsd %xmm1, 176(%rbp)     /* pstar */

    /* NR = SR - uR */
    movsd 136(%rbp), %xmm0
    subsd 64(%rbp), %xmm0
    movsd %xmm0, 192(%rbp)     /* NR */

    /* DL = SL - qstar ; DR = SR - qstar */
    movsd 128(%rbp), %xmm0
    subsd 160(%rbp), %xmm0
    movsd %xmm0, 200(%rbp)     /* DL */
    movsd 136(%rbp), %xmm0
    subsd 160(%rbp), %xmm0
    movsd %xmm0, 208(%rbp)     /* DR */

    /* FL: rho*u, rho*u*u+p, rho*u*v, rho*u*w, (E+p)*u */
    movsd 0(%rbp), %xmm0    /* rhoL */
    movsd 8(%rbp), %xmm1    /* uL */
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, 224(%rbp)  /* FL0 */

    movsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    addsd 32(%rbp), %xmm3
    movsd %xmm3, 232(%rbp)  /* FL1 */

    movsd 224(%rbp), %xmm3
    mulsd 16(%rbp), %xmm3
    movsd %xmm3, 240(%rbp)  /* FL2 */

    movsd 224(%rbp), %xmm3
    mulsd 24(%rbp), %xmm3
    movsd %xmm3, 248(%rbp)  /* FL3 */

    movsd 144(%rbp), %xmm3  /* EL */
    addsd 32(%rbp), %xmm3
    mulsd 8(%rbp), %xmm3
    movsd %xmm3, 256(%rbp)  /* FL4 */

    /* FR */
    movsd 56(%rbp), %xmm0
    movsd 64(%rbp), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, 264(%rbp)  /* FR0 */

    movsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    addsd 88(%rbp), %xmm3
    movsd %xmm3, 272(%rbp)  /* FR1 */

    movsd 264(%rbp), %xmm3
    mulsd 72(%rbp), %xmm3
    movsd %xmm3, 280(%rbp)  /* FR2 */

    movsd 264(%rbp), %xmm3
    mulsd 80(%rbp), %xmm3
    movsd %xmm3, 288(%rbp)  /* FR3 */

    movsd 152(%rbp), %xmm3  /* ER */
    addsd 88(%rbp), %xmm3
    mulsd 64(%rbp), %xmm3
    movsd %xmm3, 296(%rbp)  /* FR4 */

    /* UL */
    movsd 0(%rbp), %xmm0
    movsd %xmm0, 304(%rbp)  /* UL0 */
    movsd 0(%rbp), %xmm0
    mulsd 8(%rbp), %xmm0
    movsd %xmm0, 312(%rbp)  /* UL1 */
    movsd 0(%rbp), %xmm0
    mulsd 16(%rbp), %xmm0
    movsd %xmm0, 320(%rbp)  /* UL2 */
    movsd 0(%rbp), %xmm0
    mulsd 24(%rbp), %xmm0
    movsd %xmm0, 328(%rbp)  /* UL3 */
    movsd 144(%rbp), %xmm0
    movsd %xmm0, 336(%rbp)  /* UL4 */

    /* UR */
    movsd 56(%rbp), %xmm0
    movsd %xmm0, 344(%rbp)
    movsd 56(%rbp), %xmm0
    mulsd 64(%rbp), %xmm0
    movsd %xmm0, 352(%rbp)
    movsd 56(%rbp), %xmm0
    mulsd 72(%rbp), %xmm0
    movsd %xmm0, 360(%rbp)
    movsd 56(%rbp), %xmm0
    mulsd 80(%rbp), %xmm0
    movsd %xmm0, 368(%rbp)
    movsd 152(%rbp), %xmm0
    movsd %xmm0, 376(%rbp)

    /* UsL */
    movsd 0(%rbp), %xmm0
    mulsd 184(%rbp), %xmm0   /* rhoL*NL */
    divsd 200(%rbp), %xmm0   /* /DL */
    movsd %xmm0, 384(%rbp)   /* UsL0 */

    movsd %xmm0, %xmm1
    mulsd 160(%rbp), %xmm1   /* *qstar */
    movsd %xmm1, 392(%rbp)   /* UsL1 */

    movsd 0(%rbp), %xmm1
    mulsd 16(%rbp), %xmm1
    mulsd 184(%rbp), %xmm1
    divsd 200(%rbp), %xmm1
    movsd %xmm1, 400(%rbp)   /* UsL2 */

    movsd 0(%rbp), %xmm1
    mulsd 24(%rbp), %xmm1
    mulsd 184(%rbp), %xmm1
    divsd 200(%rbp), %xmm1
    movsd %xmm1, 408(%rbp)   /* UsL3 */

    movsd 144(%rbp), %xmm1
    mulsd 184(%rbp), %xmm1   /* EL*NL */
    movsd 176(%rbp), %xmm2
    mulsd 160(%rbp), %xmm2   /* pstar*qstar */
    addsd %xmm2, %xmm1
    movsd 32(%rbp), %xmm2
    mulsd 8(%rbp), %xmm2     /* pL*uL */
    subsd %xmm2, %xmm1
    divsd 200(%rbp), %xmm1
    movsd %xmm1, 416(%rbp)   /* UsL4 */

    /* UsR */
    movsd 56(%rbp), %xmm0
    mulsd 192(%rbp), %xmm0
    divsd 208(%rbp), %xmm0
    movsd %xmm0, 424(%rbp)   /* UsR0 */

    movsd %xmm0, %xmm1
    mulsd 160(%rbp), %xmm1
    movsd %xmm1, 432(%rbp)   /* UsR1 */

    movsd 56(%rbp), %xmm1
    mulsd 72(%rbp), %xmm1
    mulsd 192(%rbp), %xmm1
    divsd 208(%rbp), %xmm1
    movsd %xmm1, 440(%rbp)   /* UsR2 */

    movsd 56(%rbp), %xmm1
    mulsd 80(%rbp), %xmm1
    mulsd 192(%rbp), %xmm1
    divsd 208(%rbp), %xmm1
    movsd %xmm1, 448(%rbp)   /* UsR3 */

    movsd 152(%rbp), %xmm1
    mulsd 192(%rbp), %xmm1
    movsd 176(%rbp), %xmm2
    mulsd 160(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd 88(%rbp), %xmm2
    mulsd 64(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd 208(%rbp), %xmm1
    movsd %xmm1, 456(%rbp)   /* UsR4 */

    /* Determine which solver to use */
    testq %r14, %r14
    jz .Luse_hllc

    movq %rbx, %rax
    movq (%r13,%rax,8), %rcx    /* shock[f]   -> cell f-1 */
    movq %rbx, %rax
    incq %rax
    movq (%r13,%rax,8), %rdx    /* shock[f+1] -> cell f */
    orq %rdx, %rcx
    testq %rcx, %rcx
    jnz .Luse_hlle
    jmp .Luse_hllc

.Luse_hlle:
    movsd 128(%rbp), %xmm0    /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lhlle_FL

    movsd 136(%rbp), %xmm2   /* SR */
    comisd %xmm1, %xmm2
    jb .Lhlle_FR

    /* middle: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd 136(%rbp), %xmm10
    movsd 128(%rbp), %xmm11
    movsd %xmm10, %xmm12
    subsd %xmm11, %xmm12
    movsd %xmm12, 168(%rbp)   /* denom = SR-SL, reuse scratch slot 168 */

    xorl %ecx, %ecx
.Lhlle_mix_loop:
    movq %rcx, %rax
    leaq (%rax,%rax,4), %rax     /* *5 */
    leaq 224(%rbp,%rax,8), %r8   /* FL ptr */
    leaq 264(%rbp,%rax,8), %r9   /* FR ptr */
    leaq 304(%rbp,%rax,8), %rdx  /* UL ptr */
    leaq 344(%rbp,%rax,8), %rdi  /* UR ptr */

    movsd (%r8), %xmm0
    mulsd 136(%rbp), %xmm0    /* SR*FL */
    movsd (%r9), %xmm1
    mulsd 128(%rbp), %xmm1    /* SL*FR */
    subsd %xmm1, %xmm0

    movsd (%rdi), %xmm2
    subsd (%rdx), %xmm2       /* UR-UL */
    mulsd 136(%rbp), %xmm2
    mulsd 128(%rbp), %xmm2
    addsd %xmm2, %xmm0
    divsd 168(%rbp), %xmm0
    movsd %xmm0, 464(%rbp,%rax,8)

    incq %rcx
    cmpq $5, %rcx
    jl .Lhlle_mix_loop
    jmp .Lstore_result

.Lhlle_FL:
    movsd 224(%rbp), %xmm0
    movsd %xmm0, 464(%rbp)
    movsd 232(%rbp), %xmm0
    movsd %xmm0, 472(%rbp)
    movsd 240(%rbp), %xmm0
    movsd %xmm0, 480(%rbp)
    movsd 248(%rbp), %xmm0
    movsd %xmm0, 488(%rbp)
    movsd 256(%rbp), %xmm0
    movsd %xmm0, 496(%rbp)
    jmp .Lstore_result

.Lhlle_FR:
    movsd 264(%rbp), %xmm0
    movsd %xmm0, 464(%rbp)
    movsd 272(%rbp), %xmm0
    movsd %xmm0, 472(%rbp)
    movsd 280(%rbp), %xmm0
    movsd %xmm0, 480(%rbp)
    movsd 288(%rbp), %xmm0
    movsd %xmm0, 488(%rbp)
    movsd 296(%rbp), %xmm0
    movsd %xmm0, 496(%rbp)
    jmp .Lstore_result

.Luse_hllc:
    movsd 128(%rbp), %xmm0   /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lhllc_notSLge0

    movsd 224(%rbp), %xmm2
    movsd %xmm2, 464(%rbp)
    movsd 232(%rbp), %xmm2
    movsd %xmm2, 472(%rbp)
    movsd 240(%rbp), %xmm2
    movsd %xmm2, 480(%rbp)
    movsd 248(%rbp), %xmm2
    movsd %xmm2, 488(%rbp)
    movsd 256(%rbp), %xmm2
    movsd %xmm2, 496(%rbp)
    jmp .Lstore_result

.Lhllc_notSLge0:
    movsd 160(%rbp), %xmm0   /* qstar */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lhllc_qneg

    /* qstar >= 0: F = FL + SL*(UsL - UL) */
    xorl %ecx, %ecx
.Lhllc_left_loop:
    movq %rcx, %rax
    leaq (%rax,%rax,4), %rax
    movsd 224(%rbp,%rax,8), %xmm2   /* FL[i] */
    movsd 384(%rbp,%rax,8), %xmm3   /* UsL[i] */
    subsd 304(%rbp,%rax,8), %xmm3   /* -UL[i] */
    mulsd 128(%rbp), %xmm3          /* *SL */
    addsd %xmm3, %xmm2
    movsd %xmm2, 464(%rbp,%rax,8)
    incq %rcx
    cmpq $5, %rcx
    jl .Lhllc_left_loop
    jmp .Lstore_result

.Lhllc_qneg:
    movsd 136(%rbp), %xmm0   /* SR */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lhllc_FR_only

    /* SR >= 0: F = FR + SR*(UsR - UR) */
    xorl %ecx, %ecx
.Lhllc_right_loop:
    movq %rcx, %rax
    leaq (%rax,%rax,4), %rax
    movsd 264(%rbp,%rax,8), %xmm2   /* FR[i] */
    movsd 424(%rbp,%rax,8), %xmm3   /* UsR[i] */
    subsd 344(%rbp,%rax,8), %xmm3   /* -UR[i] */
    mulsd 136(%rbp), %xmm3          /* *SR */
    addsd %xmm3, %xmm2
    movsd %xmm2, 464(%rbp,%rax,8)
    incq %rcx
    cmpq $5, %rcx
    jl .Lhllc_right_loop
    jmp .Lstore_result

.Lhllc_FR_only:
    movsd 264(%rbp), %xmm2
    movsd %xmm2, 464(%rbp)
    movsd 272(%rbp), %xmm2
    movsd %xmm2, 472(%rbp)
    movsd 280(%rbp), %xmm2
    movsd %xmm2, 480(%rbp)
    movsd 288(%rbp), %xmm2
    movsd %xmm2, 488(%rbp)
    movsd 296(%rbp), %xmm2
    movsd %xmm2, 496(%rbp)
    jmp .Lstore_result

.Lstore_result:
    movq %rbx, %rax
    leaq (%rax,%rax,4), %rax     /* *5 */
    leaq (%r15,%rax,8), %rax

    movsd 464(%rbp), %xmm0
    movsd %xmm0, 0(%rax)
    movsd 472(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd 480(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd 488(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd 496(%rbp), %xmm0
    movsd %xmm0, 32(%rax)

    /* restore tiny into slot 504 (unchanged, since we never wrote 504 during
       this iteration's body) -- nothing to do, it's intact */
    incq %rbx
    jmp .Lface_loop

.Lzero_flux:
    movq %rbx, %rax
    leaq (%rax,%rax,4), %rax
    leaq (%r15,%rax,8), %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    incq %rbx
    jmp .Lface_loop

.Ldone:
    add $512, %rsp
    pop %r9                /* discard saved flux ptr (already consumed) */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
