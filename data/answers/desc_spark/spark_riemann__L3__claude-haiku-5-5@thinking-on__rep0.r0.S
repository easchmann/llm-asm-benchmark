/* void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * rdi=n  rsi=qm  rdx=qp  rcx=shock  r8=hybrid  xmm0=tiny  r9=flux
 */

    .equ TINY,   0
    .equ FLUXP,  8
    .equ RL,    16
    .equ UL,    24
    .equ VL,    32
    .equ WL,    40
    .equ PL,    48
    .equ ENL,   56
    .equ CL,    64
    .equ RR,    72
    .equ UR,    80
    .equ VR,    88
    .equ WR,    96
    .equ PR,   104
    .equ ENR,  112
    .equ CR,   120
    .equ SLV,  128
    .equ SRV,  136
    .equ QSV,  144
    .equ PSV,  152
    .equ CONSL, 160          /* 160..192 */
    .equ CONSR, 200          /* 200..232 */
    .equ FLXL,  240          /* 240..272 */
    .equ FLXR,  280          /* 280..312 */
    .equ OUT,   320          /* 320..352 */
    .equ FRAME, 376

/* Load one state (src points to 7 doubles) and store primitive
 * variables, total energy and sound speed into stack slots. */
    .macro LOADSTATE src, o_r, o_u, o_v, o_w, o_p, o_en, o_c
    movsd 0(\src), %xmm0
    movsd 8(\src), %xmm1
    movsd 16(\src), %xmm2
    movsd 24(\src), %xmm3
    movsd 32(\src), %xmm4
    movsd 40(\src), %xmm5
    movsd 48(\src), %xmm6
    movapd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movapd %xmm2, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm7
    movapd %xmm3, %xmm8
    mulsd %xmm3, %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm0, %xmm7
    mulsd half(%rip), %xmm7
    addsd %xmm6, %xmm7
    movapd %xmm5, %xmm8
    mulsd %xmm4, %xmm8
    divsd %xmm0, %xmm8
    sqrtsd %xmm8, %xmm8
    movsd %xmm0, \o_r(%rsp)
    movsd %xmm1, \o_u(%rsp)
    movsd %xmm2, \o_v(%rsp)
    movsd %xmm3, \o_w(%rsp)
    movsd %xmm4, \o_p(%rsp)
    movsd %xmm7, \o_en(%rsp)
    movsd %xmm8, \o_c(%rsp)
    .endm

/* Conserved vector and physical flux of one side. */
    .macro DOSIDE o_r, o_u, o_v, o_w, o_p, o_en, cb, fb
    movsd \o_r(%rsp), %xmm0
    movsd \o_u(%rsp), %xmm1
    movsd \o_v(%rsp), %xmm2
    movsd \o_w(%rsp), %xmm3
    movsd \o_p(%rsp), %xmm4
    movsd \o_en(%rsp), %xmm5
    movsd %xmm0, \cb+0(%rsp)
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6                 /* rho*u */
    movsd %xmm6, \cb+8(%rsp)
    movapd %xmm0, %xmm7
    mulsd %xmm2, %xmm7                 /* rho*v */
    movsd %xmm7, \cb+16(%rsp)
    movapd %xmm0, %xmm8
    mulsd %xmm3, %xmm8                 /* rho*w */
    movsd %xmm8, \cb+24(%rsp)
    movsd %xmm5, \cb+32(%rsp)          /* E */
    movsd %xmm6, \fb+0(%rsp)           /* rho*u */
    movapd %xmm6, %xmm9
    mulsd %xmm1, %xmm9
    addsd %xmm4, %xmm9                 /* rho*u*u + p */
    movsd %xmm9, \fb+8(%rsp)
    movapd %xmm6, %xmm9
    mulsd %xmm2, %xmm9                 /* rho*u*v */
    movsd %xmm9, \fb+16(%rsp)
    movapd %xmm6, %xmm9
    mulsd %xmm3, %xmm9                 /* rho*u*w */
    movsd %xmm9, \fb+24(%rsp)
    movapd %xmm5, %xmm9
    addsd %xmm4, %xmm9
    mulsd %xmm1, %xmm9                 /* (E+p)*u */
    movsd %xmm9, \fb+32(%rsp)
    .endm

/* Star state of the chosen side, flux = physical flux + S*(star - cons).
 * Result goes to OUT. Uses xmm0..xmm13; xmm0 holds S. */
    .macro FINK starreg, cbk, fbk, outk
    movsd \cbk(%rsp), %xmm12
    movapd \starreg, %xmm13
    subsd %xmm12, %xmm13
    mulsd %xmm0, %xmm13
    addsd \fbk(%rsp), %xmm13
    movsd %xmm13, \outk(%rsp)
    .endm

    .macro STARSIDE o_r, o_u, o_v, o_w, o_p, o_en, cb, fb, o_s
    movsd \o_s(%rsp), %xmm0            /* S */
    movsd QSV(%rsp), %xmm1             /* qs */
    movapd %xmm0, %xmm3
    subsd \o_u(%rsp), %xmm3            /* S-u */
    movapd %xmm0, %xmm4
    subsd %xmm1, %xmm4                 /* S-qs */
    movapd %xmm3, %xmm5
    divsd %xmm4, %xmm5                 /* r = (S-u)/(S-qs) */
    movsd \o_r(%rsp), %xmm6
    mulsd %xmm5, %xmm6                 /* star0 = rho*r */
    movapd %xmm6, %xmm7
    mulsd %xmm1, %xmm7                 /* star1 = rho*r*qs */
    movsd \o_v(%rsp), %xmm8
    mulsd %xmm6, %xmm8                 /* star2 = rho*v*r */
    movsd \o_w(%rsp), %xmm9
    mulsd %xmm6, %xmm9                 /* star3 = rho*w*r */
    movsd PSV(%rsp), %xmm10
    mulsd %xmm1, %xmm10                /* ps*qs */
    movsd \o_p(%rsp), %xmm11
    mulsd \o_u(%rsp), %xmm11           /* p*u */
    subsd %xmm11, %xmm10
    divsd %xmm4, %xmm10                /* (ps*qs - p*u)/(S-qs) */
    movsd \o_en(%rsp), %xmm11
    mulsd %xmm5, %xmm11                /* E*r */
    addsd %xmm10, %xmm11               /* star4 */
    FINK %xmm6,  \cb+0,  \fb+0,  OUT+0
    FINK %xmm7,  \cb+8,  \fb+8,  OUT+8
    FINK %xmm8,  \cb+16, \fb+16, OUT+16
    FINK %xmm9,  \cb+24, \fb+24, OUT+24
    FINK %xmm11, \cb+32, \fb+32, OUT+32
    .endm

/* Zero-flux test: jump to zero_flux if 0 < x < tiny. */
    .macro TINYCHK xr, skiplbl
    ucomisd %xmm15, \xr
    jbe \skiplbl
    ucomisd %xmm14, \xr
    jb zero_flux
\skiplbl:
    .endm

/* HLLE middle flux for one component at offset \off. */
    .macro HLLEK off
    movsd FLXL+\off(%rsp), %xmm4
    mulsd %xmm1, %xmm4                 /* SR*FL */
    movsd FLXR+\off(%rsp), %xmm5
    mulsd %xmm0, %xmm5                 /* SL*FR */
    subsd %xmm5, %xmm4
    movsd CONSR+\off(%rsp), %xmm6
    subsd CONSL+\off(%rsp), %xmm6      /* UR - UL */
    mulsd %xmm2, %xmm6                 /* * SR*SL */
    addsd %xmm6, %xmm4
    divsd %xmm3, %xmm4                 /* / (SR-SL) */
    movsd %xmm4, OUT+\off(%rsp)
    .endm

/* Copy one flux component from \src to OUT. */
    .macro CPK src, off
    movsd \src+\off(%rsp), %xmm4
    movsd %xmm4, OUT+\off(%rsp)
    .endm

    .section .rodata
    .align 8
half:
    .double 0.5

    .text
    .globl spark_riemann
    .type spark_riemann, @function
spark_riemann:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $FRAME, %rsp
    mov %rdi, %r12                     /* n */
    mov %rsi, %r13                     /* qm */
    mov %rdx, %r14                     /* qp */
    mov %rcx, %r15                     /* shock */
    mov %r8, %rbp                      /* hybrid */
    movsd %xmm0, TINY(%rsp)
    mov %r9, FLUXP(%rsp)
    xor %ebx, %ebx                     /* f = 0 */

face_loop:
    cmp %r12, %rbx
    jg done

    imulq $56, %rbx, %rax
    lea (%r14,%rax), %r8               /* left state  = qp + 7f */
    lea 56(%r13,%rax), %r9             /* right state = qm + 7(f+1) */

    /* useHLLE = hybrid != 0 && (shock[f] || shock[f+1]) */
    mov (%r15,%rbx,8), %r10
    or 8(%r15,%rbx,8), %r10
    test %r10, %r10
    setne %r10b
    movzbl %r10b, %r10d
    test %rbp, %rbp
    setne %al
    movzbl %al, %eax
    and %eax, %r10d

    /* zero-flux check */
    pxor %xmm15, %xmm15                /* 0.0 */
    movsd TINY(%rsp), %xmm14           /* tiny */
    movsd 0(%r8), %xmm0
    TINYCHK %xmm0, t1
    movsd 32(%r8), %xmm0
    TINYCHK %xmm0, t2
    movsd 0(%r9), %xmm0
    TINYCHK %xmm0, t3
    movsd 32(%r9), %xmm0
    TINYCHK %xmm0, t4

    LOADSTATE %r8, RL, UL, VL, WL, PL, ENL, CL
    LOADSTATE %r9, RR, UR, VR, WR, PR, ENR, CR

    /* wave speeds */
    movsd UL(%rsp), %xmm0
    subsd CL(%rsp), %xmm0
    movsd UR(%rsp), %xmm1
    subsd CR(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, SLV(%rsp)
    movsd UL(%rsp), %xmm0
    addsd CL(%rsp), %xmm0
    movsd UR(%rsp), %xmm1
    addsd CR(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, SRV(%rsp)

    /* physical fluxes and conserved vectors */
    DOSIDE RL, UL, VL, WL, PL, ENL, CONSL, FLXL
    DOSIDE RR, UR, VR, WR, PR, ENR, CONSR, FLXR

    test %r10d, %r10d
    jz hllc_path

    /* ---- HLLE ---- */
    movsd SLV(%rsp), %xmm0
    ucomisd %xmm15, %xmm0
    ja use_L                           /* SL > 0 */
    movsd SRV(%rsp), %xmm1
    ucomisd %xmm15, %xmm1
    jb use_R                           /* SR < 0 */
    movapd %xmm1, %xmm2
    mulsd %xmm0, %xmm2                 /* SR*SL */
    movapd %xmm1, %xmm3
    subsd %xmm0, %xmm3                 /* SR-SL */
    HLLEK 0
    HLLEK 8
    HLLEK 16
    HLLEK 24
    HLLEK 32
    jmp store_out

    /* ---- HLLC ---- */
hllc_path:
    movsd SLV(%rsp), %xmm0
    ucomisd %xmm15, %xmm0
    jae use_L                          /* SL >= 0 */

    /* qs numerator and denominator */
    movsd SRV(%rsp), %xmm3
    subsd UR(%rsp), %xmm3              /* SR-uR */
    movsd RR(%rsp), %xmm4
    mulsd UR(%rsp), %xmm4              /* rhoR*uR */
    mulsd %xmm3, %xmm4                 /* rhoR*uR*(SR-uR) */
    movsd SLV(%rsp), %xmm5
    subsd UL(%rsp), %xmm5              /* SL-uL */
    movsd RL(%rsp), %xmm6
    mulsd UL(%rsp), %xmm6              /* rhoL*uL */
    mulsd %xmm5, %xmm6                 /* rhoL*uL*(SL-uL) */
    subsd %xmm6, %xmm4
    addsd PL(%rsp), %xmm4
    subsd PR(%rsp), %xmm4              /* numerator */
    movsd RR(%rsp), %xmm7
    mulsd %xmm3, %xmm7                 /* rhoR*(SR-uR) */
    movsd RL(%rsp), %xmm8
    mulsd %xmm5, %xmm8                 /* rhoL*(SL-uL) */
    subsd %xmm8, %xmm7                 /* denominator */
    divsd %xmm7, %xmm4                 /* qs */
    movsd %xmm4, QSV(%rsp)

    /* contact pressure ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movapd %xmm4, %xmm9
    subsd UL(%rsp), %xmm9              /* qs-uL */
    mulsd %xmm9, %xmm8                 /* rhoL*(SL-uL)*(qs-uL) */
    addsd PL(%rsp), %xmm8
    movsd %xmm8, PSV(%rsp)

    movsd QSV(%rsp), %xmm4
    ucomisd %xmm15, %xmm4
    jae hllc_left_side                 /* qs >= 0 */
    movsd SRV(%rsp), %xmm1
    ucomisd %xmm15, %xmm1
    jb use_R                           /* SR < 0 */
    STARSIDE RR, UR, VR, WR, PR, ENR, CONSR, FLXR, SRV
    jmp store_out

hllc_left_side:
    STARSIDE RL, UL, VL, WL, PL, ENL, CONSL, FLXL, SLV
    jmp store_out

    /* ---- copy physical flux ---- */
use_L:
    CPK FLXL, 0
    CPK FLXL, 8
    CPK FLXL, 16
    CPK FLXL, 24
    CPK FLXL, 32
    jmp store_out

use_R:
    CPK FLXR, 0
    CPK FLXR, 8
    CPK FLXR, 16
    CPK FLXR, 24
    CPK FLXR, 32
    jmp store_out

    /* ---- zero flux ---- */
zero_flux:
    pxor %xmm0, %xmm0
    movsd %xmm0, OUT+0(%rsp)
    movsd %xmm0, OUT+8(%rsp)
    movsd %xmm0, OUT+16(%rsp)
    movsd %xmm0, OUT+24(%rsp)
    movsd %xmm0, OUT+32(%rsp)

    /* ---- store 5 components of face f ---- */
store_out:
    mov FLUXP(%rsp), %rax
    imulq $40, %rbx, %rcx              /* 5*f*8 bytes */
    addq %rcx, %rax
    movsd OUT+0(%rsp), %xmm0
    movsd %xmm0, 0(%rax)
    movsd OUT+8(%rsp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd OUT+16(%rsp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd OUT+24(%rsp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd OUT+32(%rsp), %xmm0
    movsd %xmm0, 32(%rax)

    inc %rbx
    jmp face_loop

done:
    add $FRAME, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size spark_riemann, .-spark_riemann

    .section .note.GNU-stack,"",@progbits
