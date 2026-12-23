/* spark_riemann: HLLC Riemann solver with HLLE switch (x86-64, SysV ABI, GNU as)
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny, double *flux);
 *
 * Arguments: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
 */

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .text

/* Stack frame slots (byte offsets from %rsp):
 *   0..48    left  state: rho,u,v,w,p,gamma,eps
 *   56..104  right state: rho,u,v,w,p,gamma,eps
 *   112 cL, 120 cR, 128 SL, 136 SR, 144 EL, 152 ER
 *   160..192 FL[0..4],  200..232 FR[0..4]
 *   240..272 UL[0..4],  280..312 UR[0..4]
 *   320 q*, 328 p*, 336 NL, 344 NR, 352 DL, 360 DR
 *   368..400 U*L[0..4], 408..440 U*R[0..4]
 *   448..480 RES[0..4] (chosen flux for current face)
 *   528 tiny, 536 face index f, 544 useHLLE flag, 552 SR*SL
 */

/* Load 7 doubles from (\src) into frame slots \dst .. \dst+48 */
.macro LOAD7 src, dst
    movsd 0(\src), %xmm0
    movsd %xmm0, \dst+0(%rsp)
    movsd 8(\src), %xmm0
    movsd %xmm0, \dst+8(%rsp)
    movsd 16(\src), %xmm0
    movsd %xmm0, \dst+16(%rsp)
    movsd 24(\src), %xmm0
    movsd %xmm0, \dst+24(%rsp)
    movsd 32(\src), %xmm0
    movsd %xmm0, \dst+32(%rsp)
    movsd 40(\src), %xmm0
    movsd %xmm0, \dst+40(%rsp)
    movsd 48(\src), %xmm0
    movsd %xmm0, \dst+48(%rsp)
.endm

/* Zero test for one variable at frame offset \off: jump to \zl if 0 < x < tiny.
 * Requires xmm1 = 0.0, xmm2 = tiny. */
.macro CHKPOS off, zl
    movsd \off(%rsp), %xmm0
    comisd %xmm1, %xmm0          /* x vs 0 */
    jbe 9f                       /* not x > 0 */
    comisd %xmm0, %xmm2          /* tiny vs x */
    ja \zl                       /* tiny > x > 0 */
9:
.endm

/* E = 0.5*rho*|u|^2 + eps, for side base offset B, store at EO */
.macro ENERGY B, EO
    movsd \B+8(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd \B+16(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd \B+24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd \B(%rsp), %xmm0
    mulsd .Lhalf(%rip), %xmm0
    addsd \B+48(%rsp), %xmm0
    movsd %xmm0, \EO(%rsp)
.endm

/* Physical flux F (to FO..FO+32) and conserved U (to UO..UO+32) for side B,
 * with total energy at EO. */
.macro FLUXM B, EO, FO, UO
    movsd \B(%rsp), %xmm0
    mulsd \B+8(%rsp), %xmm0          /* xmm0 = rho*u */
    movsd %xmm0, \FO(%rsp)           /* F0 = rho*u */
    movsd %xmm0, %xmm1
    mulsd \B+8(%rsp), %xmm1          /* rho*u*u */
    addsd \B+32(%rsp), %xmm1         /* + p */
    movsd %xmm1, \FO+8(%rsp)
    movsd %xmm0, %xmm1
    mulsd \B+16(%rsp), %xmm1         /* rho*u*v */
    movsd %xmm1, \FO+16(%rsp)
    movsd %xmm0, %xmm1
    mulsd \B+24(%rsp), %xmm1         /* rho*u*w */
    movsd %xmm1, \FO+24(%rsp)
    movsd \EO(%rsp), %xmm1
    addsd \B+32(%rsp), %xmm1         /* E + p */
    mulsd \B+8(%rsp), %xmm1          /* (E+p)*u */
    movsd %xmm1, \FO+32(%rsp)

    movsd \B(%rsp), %xmm1
    movsd %xmm1, \UO(%rsp)           /* rho */
    movsd %xmm0, \UO+8(%rsp)         /* rho*u */
    movsd \B(%rsp), %xmm1
    mulsd \B+16(%rsp), %xmm1
    movsd %xmm1, \UO+16(%rsp)        /* rho*v */
    movsd \B(%rsp), %xmm1
    mulsd \B+24(%rsp), %xmm1
    movsd %xmm1, \UO+24(%rsp)        /* rho*w */
    movsd \EO(%rsp), %xmm1
    movsd %xmm1, \UO+32(%rsp)        /* E */
.endm

    .globl spark_riemann
    .type spark_riemann, @function
spark_riemann:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $560, %rsp

    movq %rdi, %r12                  /* n */
    movq %rsi, %r13                  /* qm */
    movq %rdx, %r14                  /* qp */
    movq %rcx, %r15                  /* shock */
    movq %r8, %rbx                   /* hybrid */
    movq %r9, %rbp                   /* flux */
    movsd %xmm0, 528(%rsp)           /* tiny */
    movq $0, 536(%rsp)               /* f = 0 */

.Lloop:
    movq 536(%rsp), %rax
    cmpq %r12, %rax
    jg .Ldone

    /* rcx = 7f; left state = qp + 7f, right state = qm + 7(f+1) */
    leaq (%rax,%rax,2), %rcx
    leaq (%rax,%rcx,2), %rcx
    leaq (%r14,%rcx,8), %rdx
    leaq 56(%r13,%rcx,8), %rsi
    LOAD7 %rdx, 0
    LOAD7 %rsi, 56

    /* useHLLE = hybrid != 0 && (shock[f] || shock[f+1]) */
    xorl %r9d, %r9d
    testq %rbx, %rbx
    jz .Lnh
    movq (%r15,%rax,8), %rcx
    orq 8(%r15,%rax,8), %rcx
    jz .Lnh
    movl $1, %r9d
.Lnh:
    movq %r9, 544(%rsp)

    /* zero-flux test on rho and p of both sides */
    xorpd %xmm1, %xmm1
    movsd 528(%rsp), %xmm2
    CHKPOS 0, .Lzero
    CHKPOS 32, .Lzero
    CHKPOS 56, .Lzero
    CHKPOS 88, .Lzero

    /* c_L = sqrt(gamma_L p_L / rho_L), c_R likewise */
    movsd 40(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    divsd 0(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%rsp)

    movsd 96(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    divsd 56(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rsp)

    /* S_L = min(uL - cL, uR - cR) */
    movsd 8(%rsp), %xmm0
    subsd 112(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    subsd 120(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 128(%rsp)

    /* S_R = max(uL + cL, uR + cR) */
    movsd 8(%rsp), %xmm0
    addsd 112(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    addsd 120(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 136(%rsp)

    /* energies */
    ENERGY 0, 144
    ENERGY 56, 152

    /* fluxes and conserved states */
    FLUXM 0, 144, 160, 240
    FLUXM 56, 152, 200, 280

    /* N_L = S_L - uL, N_R = S_R - uR */
    movsd 128(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    movsd %xmm0, 336(%rsp)
    movsd 136(%rsp), %xmm0
    subsd 64(%rsp), %xmm0
    movsd %xmm0, 344(%rsp)

    /* q* numerator: rhoR uR NR - rhoL uL NL + pL - pR */
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    mulsd 344(%rsp), %xmm0
    movsd 0(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    mulsd 336(%rsp), %xmm1
    subsd %xmm1, %xmm0
    addsd 32(%rsp), %xmm0
    subsd 88(%rsp), %xmm0
    /* q* denominator: rhoR NR - rhoL NL */
    movsd 56(%rsp), %xmm2
    mulsd 344(%rsp), %xmm2
    movsd 0(%rsp), %xmm3
    mulsd 336(%rsp), %xmm3
    subsd %xmm3, %xmm2
    divsd %xmm2, %xmm0
    movsd %xmm0, 320(%rsp)           /* q* */

    /* p* = rhoL NL (q* - uL) + pL */
    movsd 0(%rsp), %xmm0
    mulsd 336(%rsp), %xmm0
    movsd 320(%rsp), %xmm1
    subsd 8(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)           /* p* */

    /* D_L = S_L - q*, D_R = S_R - q* */
    movsd 128(%rsp), %xmm0
    subsd 320(%rsp), %xmm0
    movsd %xmm0, 352(%rsp)
    movsd 136(%rsp), %xmm0
    subsd 320(%rsp), %xmm0
    movsd %xmm0, 360(%rsp)

    /* U*_L */
    movsd 0(%rsp), %xmm0
    mulsd 336(%rsp), %xmm0
    divsd 352(%rsp), %xmm0           /* c = rhoL NL / DL */
    movsd %xmm0, 368(%rsp)
    movsd %xmm0, %xmm1
    mulsd 320(%rsp), %xmm1
    movsd %xmm1, 376(%rsp)           /* c q* */
    movsd 0(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    mulsd 336(%rsp), %xmm0
    divsd 352(%rsp), %xmm0
    movsd %xmm0, 384(%rsp)           /* rhoL vL NL / DL */
    movsd 0(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    mulsd 336(%rsp), %xmm0
    divsd 352(%rsp), %xmm0
    movsd %xmm0, 392(%rsp)           /* rhoL wL NL / DL */
    movsd 144(%rsp), %xmm0
    mulsd 336(%rsp), %xmm0           /* EL NL */
    movsd 328(%rsp), %xmm1
    mulsd 320(%rsp), %xmm1           /* p* q* */
    addsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1             /* pL uL */
    subsd %xmm1, %xmm0
    divsd 352(%rsp), %xmm0
    movsd %xmm0, 400(%rsp)

    /* U*_R */
    movsd 56(%rsp), %xmm0
    mulsd 344(%rsp), %xmm0
    divsd 360(%rsp), %xmm0           /* c = rhoR NR / DR */
    movsd %xmm0, 408(%rsp)
    movsd %xmm0, %xmm1
    mulsd 320(%rsp), %xmm1
    movsd %xmm1, 416(%rsp)           /* c q* */
    movsd 56(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    mulsd 344(%rsp), %xmm0
    divsd 360(%rsp), %xmm0
    movsd %xmm0, 424(%rsp)           /* rhoR vR NR / DR */
    movsd 56(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    mulsd 344(%rsp), %xmm0
    divsd 360(%rsp), %xmm0
    movsd %xmm0, 432(%rsp)           /* rhoR wR NR / DR */
    movsd 152(%rsp), %xmm0
    mulsd 344(%rsp), %xmm0           /* ER NR */
    movsd 328(%rsp), %xmm1
    mulsd 320(%rsp), %xmm1           /* p* q* */
    addsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1            /* pR uR */
    subsd %xmm1, %xmm0
    divsd 360(%rsp), %xmm0
    movsd %xmm0, 440(%rsp)

    /* choose flux: HLLE if useHLLE, else HLLC */
    cmpq $0, 544(%rsp)
    jne .Lhlle

    /* ---- HLLC ---- */
    xorpd %xmm1, %xmm1
    movsd 128(%rsp), %xmm0           /* SL */
    comisd %xmm1, %xmm0
    jae .Lcp_FL                      /* SL >= 0 */
    movsd 320(%rsp), %xmm0           /* q* */
    comisd %xmm1, %xmm0
    jae .Lhc_SL                      /* q* >= 0 */
    movsd 136(%rsp), %xmm0           /* SR */
    comisd %xmm1, %xmm0
    jae .Lhc_SR                      /* SR >= 0 */
    jmp .Lcp_FR

.Lhc_SL:
    xorl %r8d, %r8d
.Lhc_SL_loop:
    movsd 368(%rsp,%r8,8), %xmm0     /* U*L[v] */
    subsd 240(%rsp,%r8,8), %xmm0     /* - UL[v] */
    mulsd 128(%rsp), %xmm0           /* * SL */
    addsd 160(%rsp,%r8,8), %xmm0     /* + FL[v] */
    movsd %xmm0, 448(%rsp,%r8,8)
    addq $1, %r8
    cmpq $5, %r8
    jb .Lhc_SL_loop
    jmp .Lcopy

.Lhc_SR:
    xorl %r8d, %r8d
.Lhc_SR_loop:
    movsd 408(%rsp,%r8,8), %xmm0     /* U*R[v] */
    subsd 280(%rsp,%r8,8), %xmm0     /* - UR[v] */
    mulsd 136(%rsp), %xmm0           /* * SR */
    addsd 200(%rsp,%r8,8), %xmm0     /* + FR[v] */
    movsd %xmm0, 448(%rsp,%r8,8)
    addq $1, %r8
    cmpq $5, %r8
    jb .Lhc_SR_loop
    jmp .Lcopy

    /* ---- HLLE ---- */
.Lhlle:
    xorpd %xmm1, %xmm1
    movsd 128(%rsp), %xmm0           /* SL */
    comisd %xmm1, %xmm0
    ja .Lcp_FL                       /* SL > 0 */
    movsd 136(%rsp), %xmm0           /* SR */
    comisd %xmm0, %xmm1              /* 0 > SR */
    ja .Lcp_FR                       /* SR < 0 (and SL <= 0) */

    movsd 136(%rsp), %xmm0
    mulsd 128(%rsp), %xmm0
    movsd %xmm0, 552(%rsp)           /* SR*SL */
    movsd 136(%rsp), %xmm5
    subsd 128(%rsp), %xmm5           /* SR - SL */
    xorl %r8d, %r8d
.Lhe_loop:
    movsd 160(%rsp,%r8,8), %xmm0     /* FL[v] */
    mulsd 136(%rsp), %xmm0           /* SR FL */
    movsd 200(%rsp,%r8,8), %xmm1     /* FR[v] */
    mulsd 128(%rsp), %xmm1           /* SL FR */
    subsd %xmm1, %xmm0               /* SR FL - SL FR */
    movsd 280(%rsp,%r8,8), %xmm2     /* UR[v] */
    subsd 240(%rsp,%r8,8), %xmm2     /* UR - UL */
    mulsd 552(%rsp), %xmm2           /* SR SL (UR - UL) */
    addsd %xmm2, %xmm0
    divsd %xmm5, %xmm0               /* / (SR - SL) */
    movsd %xmm0, 448(%rsp,%r8,8)
    addq $1, %r8
    cmpq $5, %r8
    jb .Lhe_loop
    jmp .Lcopy

    /* ---- copy F_L or F_R into RES ---- */
.Lcp_FL:
    xorl %r8d, %r8d
.Lcp_FL_loop:
    movsd 160(%rsp,%r8,8), %xmm0
    movsd %xmm0, 448(%rsp,%r8,8)
    addq $1, %r8
    cmpq $5, %r8
    jb .Lcp_FL_loop
    jmp .Lcopy

.Lcp_FR:
    xorl %r8d, %r8d
.Lcp_FR_loop:
    movsd 200(%rsp,%r8,8), %xmm0
    movsd %xmm0, 448(%rsp,%r8,8)
    addq $1, %r8
    cmpq $5, %r8
    jb .Lcp_FR_loop
    jmp .Lcopy

    /* ---- zero flux ---- */
.Lzero:
    xorpd %xmm0, %xmm0
    xorl %r8d, %r8d
.Lzero_loop:
    movsd %xmm0, 448(%rsp,%r8,8)
    addq $1, %r8
    cmpq $5, %r8
    jb .Lzero_loop
    jmp .Lcopy

    /* ---- write RES to flux[5f .. 5f+4], advance f ---- */
.Lcopy:
    movq 536(%rsp), %rax
    leaq (%rax,%rax,4), %rcx         /* 5f */
    leaq (%rbp,%rcx,8), %rdi         /* &flux[5f] */
    xorl %r8d, %r8d
.Lcopy_loop:
    movsd 448(%rsp,%r8,8), %xmm0
    movsd %xmm0, (%rdi,%r8,8)
    addq $1, %r8
    cmpq $5, %r8
    jb .Lcopy_loop
    addq $1, 536(%rsp)
    jmp .Lloop

.Ldone:
    addq $560, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size spark_riemann, .-spark_riemann

    .section .note.GNU-stack,"",@progbits
