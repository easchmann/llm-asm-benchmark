/* spark_riemann: x86-64 GNU as (AT&T), System V ABI.
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * Register use:
 *   r12 = n, rbx = hybrid, r13 = &shock[f], r14 = L = qp + 7f,
 *   r15 = R = qm + 7(f+1), rbp = F = flux + 5f, r8 = f
 *   xmm15 = tiny, xmm14 = 0.0
 * Temporaries live in a 304-byte stack frame.  No calls are made.
 */

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .text
    .globl spark_riemann
    .type spark_riemann, @function

/* ---- stack frame layout (byte offsets from rsp) ---- */
    .equ S_CL, 0
    .equ S_CR, 8
    .equ S_SL, 16
    .equ S_SR, 24
    .equ S_NL, 32
    .equ S_NR, 40
    .equ S_DL, 48
    .equ S_DR, 56
    .equ S_QS, 64
    .equ S_PS, 72
    .equ A_UL, 96
    .equ A_UR, 136
    .equ A_FL, 176
    .equ A_FR, 216
    .equ A_US, 256
    .equ FRAME, 304

/* ---- macros ---- */

/* if ((x < tiny && x > 0)) goto .Lzero   with x = ptr[off] */
.macro TINYCHK ptr, off
    movsd \off(\ptr), %xmm0
    ucomisd %xmm0, %xmm15          /* flags: tiny ? x */
    jbe 1f                         /* need tiny > x */
    ucomisd %xmm14, %xmm0          /* flags: x ? 0 */
    ja .Lzero                      /* x > 0 */
1:
.endm

/* compute U[0..4] and F[0..4] for a state at ptr into frame slots */
.macro STATE ptr, uo, fo
    movsd 0(\ptr), %xmm0           /* r */
    movsd 8(\ptr), %xmm1           /* u */
    movsd 16(\ptr), %xmm2          /* v */
    movsd 24(\ptr), %xmm3          /* w */
    movsd 32(\ptr), %xmm4          /* p */
    movsd %xmm0, (\uo+0)(%rsp)     /* U0 = r */
    movapd %xmm0, %xmm5
    mulsd %xmm1, %xmm5             /* r*u */
    movsd %xmm5, (\uo+8)(%rsp)     /* U1 */
    movapd %xmm0, %xmm6
    mulsd %xmm2, %xmm6             /* r*v */
    movsd %xmm6, (\uo+16)(%rsp)    /* U2 */
    movapd %xmm0, %xmm7
    mulsd %xmm3, %xmm7             /* r*w */
    movsd %xmm7, (\uo+24)(%rsp)    /* U3 */
    movapd %xmm1, %xmm8
    mulsd %xmm1, %xmm8             /* u*u */
    movapd %xmm2, %xmm9
    mulsd %xmm2, %xmm9             /* v*v */
    addsd %xmm9, %xmm8             /* u*u + v*v */
    movapd %xmm3, %xmm9
    mulsd %xmm3, %xmm9             /* w*w */
    addsd %xmm9, %xmm8             /* u2 */
    movsd .Lhalf(%rip), %xmm9      /* 0.5 */
    mulsd %xmm0, %xmm9             /* 0.5*r */
    mulsd %xmm8, %xmm9             /* (0.5*r)*u2 */
    addsd 48(\ptr), %xmm9          /* + rhoE */
    movsd %xmm9, (\uo+32)(%rsp)    /* U4 */
    /* fluxes */
    movsd %xmm5, (\fo+0)(%rsp)     /* F0 = r*u */
    movapd %xmm5, %xmm10
    mulsd %xmm1, %xmm10
    addsd %xmm4, %xmm10            /* F0*u + p */
    movsd %xmm10, (\fo+8)(%rsp)
    movapd %xmm5, %xmm10
    mulsd %xmm2, %xmm10            /* F0*v */
    movsd %xmm10, (\fo+16)(%rsp)
    movapd %xmm5, %xmm10
    mulsd %xmm3, %xmm10            /* F0*w */
    movsd %xmm10, (\fo+24)(%rsp)
    movapd %xmm9, %xmm10
    addsd %xmm4, %xmm10            /* U4 + p */
    mulsd %xmm1, %xmm10            /* (U4+p)*u */
    movsd %xmm10, (\fo+32)(%rsp)
.endm

/* copy 5 doubles from frame offset so to F (rbp) */
.macro COPYF so
    xorl %eax, %eax
1:
    movsd \so(%rsp,%rax,8), %xmm0
    movsd %xmm0, (%rbp,%rax,8)
    incq %rax
    cmpq $5, %rax
    jb 1b
.endm

/* qs >= 0 or SR >= 0 branch: U is the chosen state, FF its flux */
.macro SIDE Uo, Fo, Ss, ns, ds, pm, um
    movsd \ns(%rsp), %xmm12        /* n */
    movsd \ds(%rsp), %xmm13        /* d */
    /* US[0] = U0*n/d */
    movsd (\Uo+0)(%rsp), %xmm0
    mulsd %xmm12, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, (A_US+0)(%rsp)
    /* US[1] = US[0]*qs */
    movapd %xmm0, %xmm1
    mulsd S_QS(%rsp), %xmm1
    movsd %xmm1, (A_US+8)(%rsp)
    /* US[2] */
    movsd (\Uo+16)(%rsp), %xmm0
    mulsd %xmm12, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, (A_US+16)(%rsp)
    /* US[3] */
    movsd (\Uo+24)(%rsp), %xmm0
    mulsd %xmm12, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, (A_US+24)(%rsp)
    /* US[4] = U4*n/d + (ps*qs - p*u)/d */
    movsd (\Uo+32)(%rsp), %xmm0
    mulsd %xmm12, %xmm0
    divsd %xmm13, %xmm0
    movsd S_PS(%rsp), %xmm1
    mulsd S_QS(%rsp), %xmm1        /* ps*qs */
    movsd \pm, %xmm2               /* p */
    movsd \um, %xmm3               /* u */
    mulsd %xmm3, %xmm2             /* p*u */
    subsd %xmm2, %xmm1             /* ps*qs - p*u */
    divsd %xmm13, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (A_US+32)(%rsp)
    /* F[v] = FF[v] + S*(US[v] - U[v]) */
    xorl %eax, %eax
1:
    movsd A_US(%rsp,%rax,8), %xmm0
    movsd \Uo(%rsp,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    mulsd \Ss(%rsp), %xmm0
    addsd \Fo(%rsp,%rax,8), %xmm0
    movsd %xmm0, (%rbp,%rax,8)
    incq %rax
    cmpq $5, %rax
    jb 1b
.endm

/* ---- function ---- */
spark_riemann:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $FRAME, %rsp

    mov %rdi, %r12                 /* n */
    mov %r8, %rbx                  /* hybrid */
    mov %rcx, %r13                 /* shock: &shock[f] */
    mov %rdx, %r14                 /* L = qp */
    lea 56(%rsi), %r15             /* R = qm + 7 */
    mov %r9, %rbp                  /* flux */
    movapd %xmm0, %xmm15           /* tiny */
    xorpd %xmm14, %xmm14           /* 0.0 */
    xor %r8d, %r8d                 /* f = 0 */

.Lloop:
    cmp %r12, %r8                  /* if f > n: done */
    jg .Ldone

    /* tiny checks on rL, rR, pL, pR */
    TINYCHK %r14, 0
    TINYCHK %r14, 32
    TINYCHK %r15, 0
    TINYCHK %r15, 32

    /* cL = sqrt(gL*pL/rL), cR = sqrt(gR*pR/rR) */
    movsd 40(%r14), %xmm1
    mulsd 32(%r14), %xmm1
    divsd 0(%r14), %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, S_CL(%rsp)

    movsd 40(%r15), %xmm2
    mulsd 32(%r15), %xmm2
    divsd 0(%r15), %xmm2
    sqrtsd %xmm2, %xmm2
    movsd %xmm2, S_CR(%rsp)

    /* SL = min(uL-cL, uR-cR) */
    movsd 8(%r14), %xmm0
    subsd S_CL(%rsp), %xmm0        /* a1 */
    movsd 8(%r15), %xmm1
    subsd S_CR(%rsp), %xmm1        /* a2 */
    movapd %xmm1, %xmm2            /* default a2 */
    ucomisd %xmm0, %xmm1           /* flags: a2 ? a1 */
    jbe 2f
    movapd %xmm0, %xmm2           /* a1 < a2 */
2:
    movsd %xmm2, S_SL(%rsp)

    /* SR = max(uL+cL, uR+cR) */
    movsd 8(%r14), %xmm0
    addsd S_CL(%rsp), %xmm0        /* b1 */
    movsd 8(%r15), %xmm1
    addsd S_CR(%rsp), %xmm1        /* b2 */
    movapd %xmm1, %xmm2            /* default b2 */
    ucomisd %xmm1, %xmm0           /* flags: b1 ? b2 */
    jbe 3f
    movapd %xmm0, %xmm2           /* b1 > b2 */
3:
    movsd %xmm2, S_SR(%rsp)

    /* states and fluxes */
    STATE %r14, A_UL, A_FL
    STATE %r15, A_UR, A_FR

    /* hybrid shock branch */
    test %rbx, %rbx
    jz .Lnoshock
    cmpq $0, (%r13)
    jne .Lshockpath
    cmpq $0, 8(%r13)
    je .Lnoshock
.Lshockpath:
    movsd S_SL(%rsp), %xmm0
    ucomisd %xmm14, %xmm0          /* SL ? 0 */
    ja .Lcopyfl
    movsd S_SR(%rsp), %xmm1
    ucomisd %xmm1, %xmm14          /* 0 ? SR */
    ja .Lcopyfr

    /* mix: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    xorl %eax, %eax
.Lmix:
    movsd S_SR(%rsp), %xmm0
    movsd S_SL(%rsp), %xmm1
    movsd A_FL(%rsp,%rax,8), %xmm2
    mulsd %xmm0, %xmm2             /* SR*FL */
    movsd A_FR(%rsp,%rax,8), %xmm3
    mulsd %xmm1, %xmm3             /* SL*FR */
    subsd %xmm3, %xmm2
    movapd %xmm0, %xmm4
    mulsd %xmm1, %xmm4             /* SR*SL */
    movsd A_UR(%rsp,%rax,8), %xmm5
    subsd A_UL(%rsp,%rax,8), %xmm5 /* UR-UL */
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    movapd %xmm0, %xmm6
    subsd %xmm1, %xmm6             /* SR-SL */
    divsd %xmm6, %xmm2
    movsd %xmm2, (%rbp,%rax,8)
    incq %rax
    cmpq $5, %rax
    jb .Lmix
    jmp .Lnext

.Lcopyfl:
    COPYF A_FL
    jmp .Lnext
.Lcopyfr:
    COPYF A_FR
    jmp .Lnext

.Lnoshock:
    /* if (SL >= 0) F = FL */
    movsd S_SL(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    jae .Lcopyfl

    /* nL, nR */
    movsd S_SL(%rsp), %xmm0
    movsd 8(%r14), %xmm1           /* uL */
    subsd %xmm1, %xmm0             /* nL = SL - uL */
    movsd %xmm0, S_NL(%rsp)
    movsd S_SR(%rsp), %xmm2
    movsd 8(%r15), %xmm3           /* uR */
    subsd %xmm3, %xmm2             /* nR = SR - uR */
    movsd %xmm2, S_NR(%rsp)

    /* qs numerator: rR*uR*nR - rL*uL*nL + pL - pR */
    movsd 0(%r15), %xmm4
    mulsd %xmm3, %xmm4
    mulsd %xmm2, %xmm4
    movsd 0(%r14), %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm0, %xmm5
    subsd %xmm5, %xmm4
    addsd 32(%r14), %xmm4
    subsd 32(%r15), %xmm4

    /* qs denominator: rR*nR - rL*nL */
    movsd 0(%r15), %xmm6
    mulsd %xmm2, %xmm6
    movsd 0(%r14), %xmm7
    mulsd %xmm0, %xmm7
    subsd %xmm7, %xmm6
    divsd %xmm6, %xmm4             /* qs */
    movsd %xmm4, S_QS(%rsp)

    /* dL = SL - qs, dR = SR - qs */
    movsd S_SL(%rsp), %xmm5
    subsd %xmm4, %xmm5
    movsd %xmm5, S_DL(%rsp)
    movsd S_SR(%rsp), %xmm6
    subsd %xmm4, %xmm6
    movsd %xmm6, S_DR(%rsp)

    /* ps = rL*nL*(qs-uL) + pL */
    movapd %xmm4, %xmm8
    subsd 8(%r14), %xmm8           /* qs - uL */
    movsd 0(%r14), %xmm9
    mulsd S_NL(%rsp), %xmm9
    mulsd %xmm8, %xmm9
    addsd 32(%r14), %xmm9
    movsd %xmm9, S_PS(%rsp)

    /* branch on qs */
    movsd S_QS(%rsp), %xmm4
    ucomisd %xmm14, %xmm4
    jae .Lqspos
    movsd S_SR(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    jae .Lrpath
    COPYF A_FR
    jmp .Lnext

.Lqspos:
    SIDE A_UL, A_FL, S_SL, S_NL, S_DL, 32(%r14), 8(%r14)
    jmp .Lnext

.Lrpath:
    SIDE A_UR, A_FR, S_SR, S_NR, S_DR, 32(%r15), 8(%r15)
    jmp .Lnext

.Lzero:
    movsd %xmm14, 0(%rbp)
    movsd %xmm14, 8(%rbp)
    movsd %xmm14, 16(%rbp)
    movsd %xmm14, 24(%rbp)
    movsd %xmm14, 32(%rbp)
    /* fall through */

.Lnext:
    add $56, %r14
    add $56, %r15
    add $8, %r13
    add $40, %rbp
    inc %r8
    jmp .Lloop

.Ldone:
    add $FRAME, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size spark_riemann, .-spark_riemann
    .section .note.GNU-stack,"",@progbits
