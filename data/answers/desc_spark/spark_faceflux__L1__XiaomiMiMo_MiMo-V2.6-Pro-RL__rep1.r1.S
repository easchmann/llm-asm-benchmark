/*
 * spark_faceflux
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux);
 *
 * x86-64 System V ABI, GNU assembler, AT&T syntax.  SSE2 only.
 *
 * Stack frame, offsets from %rsp:
 *   0 .. SC_FLEN-1 : saved arguments and scratch
 *   SC_FLEN        : flat[n+2]      (8 bytes per element)
 *                    left[n+2][7]   (56 bytes per element)
 *                    right[n+2][7]  (56 bytes per element)
 */

    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

    .equ SC_TINY,    0
    .equ SC_SMALLD,  8
    .equ SC_SMALLP,  16
    .equ SC_CVISC,   24
    .equ SC_HYBRID,  32
    .equ SC_N,       40
    .equ SC_Q,       48
    .equ SC_SHOCK,   56
    .equ SC_FLUX,    64
    .equ SC_FLAT,    72
    .equ SC_LEFT,    80
    .equ SC_RIGHT,   88
    .equ SC_N2,      96
    .equ SC_B1,      104
    .equ SC_B2,      112
    .equ SC_B3,      120
    .equ SC_C1,      128
    .equ SC_C2,      136
    .equ SC_C3,      144
    .equ SC_SL,      160
    .equ SC_SR,      168
    .equ SC_QS,      176
    .equ SC_PS,      184
    .equ SC_UL,      240
    .equ SC_UR,      280
    .equ SC_FL,      320
    .equ SC_FR,      360
    .equ SC_OUT,     400
    .equ SC_W,       440
    .equ SC_CA,      440
    .equ SC_CB,      480
    .equ SC_FSIZE,   528
    .equ SC_FLEN,    576

spark_faceflux:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* ---- frame : SC_FLEN + 120*(n+2), rounded up to 16 ---- */
    leaq 2(%rdi), %r11                 /* n2 = n+2 */
    imulq $120, %r11, %rax
    addq $(SC_FLEN + 15), %rax
    andq $-16, %rax
    subq %rax, %rsp
    movq %rax, SC_FSIZE(%rsp)

    movq %rdi, SC_N(%rsp)
    movq %rsi, SC_Q(%rsp)
    movq %rdx, SC_SHOCK(%rsp)
    movq %rcx, SC_HYBRID(%rsp)
    movq %r8,  SC_FLUX(%rsp)
    movq %r11, SC_N2(%rsp)
    movsd %xmm0, SC_TINY(%rsp)
    movsd %xmm1, SC_SMALLD(%rsp)
    movsd %xmm2, SC_SMALLP(%rsp)
    movsd %xmm3, SC_CVISC(%rsp)

    leaq SC_FLEN(%rsp), %rax           /* flat base */
    movq %rax, SC_FLAT(%rsp)
    movq %r11, %rcx
    shlq $3, %rcx                      /* 8*n2 */
    leaq (%rax,%rcx), %rdx
    movq %rdx, SC_LEFT(%rsp)           /* flat + 8*n2 */
    leaq (%rax,%rcx,8), %rdx
    movq %rdx, SC_RIGHT(%rsp)          /* flat + 64*n2 */

    /* ============================================================
     * 1.  flattening coefficients,  c = -1 .. n
     * ============================================================ */
    movq SC_FLAT(%rsp), %r14
    movq SC_Q(%rsp), %r13
    movq SC_N2(%rsp), %r15
    xorl %r12d, %r12d                  /* cidx = c+1 */
.Lflat:
    leaq 2(%r12), %r11                 /* j+4 for j = c-1 */
    imulq $56, %r11, %r11
    addq %r13, %r11                    /* base of cell j = c-1 */
    movsd c_one(%rip), %xmm12          /* m = 1 */
    movl $3, %ebx                      /* j = c-1, c, c+1 */
.Lflatj:
    movsd 88(%r11), %xmm0
    subsd -24(%r11), %xmm0
    andpd c_abs(%rip), %xmm0           /* d1 */
    movsd 144(%r11), %xmm1
    subsd -80(%r11), %xmm1
    andpd c_abs(%rip), %xmm1           /* d2 */
    movsd c_xmin(%rip), %xmm2
    maxsd %xmm1, %xmm2                 /* max(d2, 1e-99) */
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3                 /* beta */
    movsd 40(%r11), %xmm4
    mulsd 32(%r11), %xmm4              /* gamma*p */
    divsd %xmm4, %xmm0                 /* z */

    /* g = max(0, min(1, (0.85-beta)/(0.85-0.75))) */
    movsd c_085(%rip), %xmm5
    subsd %xmm3, %xmm5
    movsd c_085(%rip), %xmm2
    subsd c_075(%rip), %xmm2           /* 0.85 - 0.75 */
    divsd %xmm2, %xmm5
    minsd c_one(%rip), %xmm5
    maxsd c_zero(%rip), %xmm5          /* g */

    movsd 64(%r11), %xmm6              /* u[j+1] */
    comisd -48(%r11), %xmm6            /* u[j-1] */
    jae .Lflatnc
    /* u[j+1] < u[j-1] : g = max(g, min(1, (0.75-z)/(0.75-0.25))) */
    movsd c_075(%rip), %xmm7
    subsd %xmm0, %xmm7
    movsd c_075(%rip), %xmm2
    subsd c_quart(%rip), %xmm2         /* 0.75 - 0.25 */
    divsd %xmm2, %xmm7
    minsd c_one(%rip), %xmm7
    maxsd %xmm7, %xmm5
    jmp .Lflatap
.Lflatnc:
    movsd c_one(%rip), %xmm5           /* g = 1 */
.Lflatap:
    minsd %xmm5, %xmm12                /* m = min(m, g) */
    addq $56, %r11
    decl %ebx
    jnz .Lflatj
    movsd %xmm12, (%r14,%r12,8)
    incq %r12
    cmpq %r15, %r12
    jb .Lflat

    /* ============================================================
     * 2.  WENO face states  left[c][k], right[c][k],  k = 0..6
     * ============================================================ */
    movq SC_Q(%rsp), %r13
    movq SC_FLAT(%rsp), %r14
    movq SC_LEFT(%rsp), %rbx
    movq SC_RIGHT(%rsp), %r12
    movq SC_N2(%rsp), %r8
    xorl %r15d, %r15d
.Lstate:
    leaq 1(%r15), %r11                 /* base of cell c-2 */
    imulq $56, %r11, %r11
    addq %r13, %r11
    movsd (%r14,%r15,8), %xmm13        /* flat[c] */
    imulq $56, %r15, %r10
    addq %r12, %r10                    /* right[c] */
    imulq $56, %r15, %r9
    addq %rbx, %r9                     /* left[c]  */
    xorl %ecx, %ecx
.Lkk:
    movsd (%r11,%rcx,8), %xmm0         /* s0 */
    movsd 56(%r11,%rcx,8), %xmm1       /* s1 */
    movsd 112(%r11,%rcx,8), %xmm2      /* s2 */
    movsd 168(%r11,%rcx,8), %xmm3      /* s3 */
    movsd 224(%r11,%rcx,8), %xmm4      /* s4 */

    /* --- smoothness indicators --- */
    movsd %xmm1, %xmm5
    addsd %xmm1, %xmm5                 /* 2*s1 */
    movsd %xmm5, %xmm6
    addsd %xmm5, %xmm6                 /* 4*s1 */
    movsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm2, %xmm7                 /* 3*s2 */

    movsd %xmm0, %xmm8
    subsd %xmm5, %xmm8
    addsd %xmm2, %xmm8                 /* s0-2*s1+s2 */
    movsd %xmm0, %xmm9
    subsd %xmm6, %xmm9
    addsd %xmm7, %xmm9                 /* s0-4*s1+3*s2 */
    mulsd %xmm8, %xmm8
    mulsd c_1312(%rip), %xmm8
    mulsd %xmm9, %xmm9
    mulsd c_quart(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, SC_B1(%rsp)

    movsd %xmm2, %xmm5
    addsd %xmm2, %xmm5                 /* 2*s2 */
    movsd %xmm1, %xmm8
    subsd %xmm5, %xmm8
    addsd %xmm3, %xmm8                 /* s1-2*s2+s3 */
    movsd %xmm1, %xmm9
    subsd %xmm3, %xmm9                 /* s1-s3 */
    mulsd %xmm8, %xmm8
    mulsd c_1312(%rip), %xmm8
    mulsd %xmm9, %xmm9
    mulsd c_quart(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, SC_B2(%rsp)

    movsd %xmm3, %xmm5
    addsd %xmm3, %xmm5                 /* 2*s3 */
    movsd %xmm5, %xmm6
    addsd %xmm5, %xmm6                 /* 4*s3 */
    movsd %xmm2, %xmm8
    subsd %xmm5, %xmm8
    addsd %xmm4, %xmm8                 /* s2-2*s3+s4 */
    movsd %xmm7, %xmm9                 /* 3*s2 */
    subsd %xmm6, %xmm9
    addsd %xmm4, %xmm9                 /* 3*s2-4*s3+s4 */
    mulsd %xmm8, %xmm8
    mulsd c_1312(%rip), %xmm8
    mulsd %xmm9, %xmm9
    mulsd c_quart(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, SC_B3(%rsp)

    /* --- tau and non-linear weights --- */
    movsd SC_B1(%rsp), %xmm8
    subsd SC_B3(%rsp), %xmm8
    andpd c_abs(%rip), %xmm8           /* tau */

    movsd SC_B1(%rsp), %xmm9
    addsd c_eps(%rip), %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    addsd c_one(%rip), %xmm10
    movsd %xmm10, SC_C1(%rsp)
    movsd SC_B2(%rsp), %xmm9
    addsd c_eps(%rip), %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    addsd c_one(%rip), %xmm10
    movsd %xmm10, SC_C2(%rsp)
    movsd SC_B3(%rsp), %xmm9
    addsd c_eps(%rip), %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    addsd c_one(%rip), %xmm10
    movsd %xmm10, SC_C3(%rsp)

    /* ---- right stencil  d = (0.1, 0.6, 0.3) ---- */
    movsd SC_C1(%rsp), %xmm5
    mulsd c_010(%rip), %xmm5
    movsd SC_C2(%rsp), %xmm6
    mulsd c_060(%rip), %xmm6
    movsd SC_C3(%rsp), %xmm7
    mulsd c_030(%rip), %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    movsd %xmm5, %xmm9
    divsd %xmm8, %xmm9
    movsd %xmm6, %xmm10
    divsd %xmm8, %xmm10
    movsd %xmm7, %xmm11
    divsd %xmm8, %xmm11

    movsd c_two(%rip), %xmm12
    mulsd %xmm0, %xmm12
    movsd c_seven(%rip), %xmm14
    mulsd %xmm1, %xmm14
    subsd %xmm14, %xmm12
    movsd c_eleven(%rip), %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm12
    mulsd %xmm9, %xmm12
    divsd c_six(%rip), %xmm12
    movsd %xmm12, %xmm15

    movsd c_five(%rip), %xmm12
    mulsd %xmm2, %xmm12
    subsd %xmm1, %xmm12
    movsd c_two(%rip), %xmm14
    mulsd %xmm3, %xmm14
    addsd %xmm14, %xmm12
    mulsd %xmm10, %xmm12
    divsd c_six(%rip), %xmm12
    addsd %xmm12, %xmm15

    movsd c_two(%rip), %xmm12
    mulsd %xmm2, %xmm12
    movsd c_five(%rip), %xmm14
    mulsd %xmm3, %xmm14
    addsd %xmm14, %xmm12
    subsd %xmm4, %xmm12
    mulsd %xmm11, %xmm12
    divsd c_six(%rip), %xmm12
    addsd %xmm12, %xmm15               /* r in xmm15 */

    /* ---- left stencil  d = (0.3, 0.6, 0.1) ---- */
    movsd SC_C1(%rsp), %xmm5
    mulsd c_030(%rip), %xmm5
    movsd SC_C2(%rsp), %xmm6
    mulsd c_060(%rip), %xmm6
    movsd SC_C3(%rsp), %xmm7
    mulsd c_010(%rip), %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    movsd %xmm5, %xmm9
    divsd %xmm8, %xmm9
    movsd %xmm6, %xmm10
    divsd %xmm8, %xmm10
    movsd %xmm7, %xmm11
    divsd %xmm8, %xmm11

    movsd c_five(%rip), %xmm12
    mulsd %xmm1, %xmm12
    subsd %xmm0, %xmm12
    movsd c_two(%rip), %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm12
    mulsd %xmm9, %xmm12
    divsd c_six(%rip), %xmm12
    movsd %xmm12, %xmm14

    movsd c_two(%rip), %xmm12
    mulsd %xmm1, %xmm12
    movsd c_five(%rip), %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm12
    subsd %xmm3, %xmm12
    mulsd %xmm10, %xmm12
    divsd c_six(%rip), %xmm12
    addsd %xmm12, %xmm14

    movsd c_eleven(%rip), %xmm12
    mulsd %xmm2, %xmm12
    movsd c_seven(%rip), %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm12
    movsd c_two(%rip), %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm12
    mulsd %xmm11, %xmm12
    divsd c_six(%rip), %xmm12
    addsd %xmm12, %xmm14               /* l in xmm14 */

    /* ---- blend with the flattening coefficient ---- */
    movsd %xmm15, %xmm12
    mulsd %xmm13, %xmm12
    movsd c_one(%rip), %xmm8
    subsd %xmm13, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm12                /* r */
    movsd %xmm14, %xmm8
    mulsd %xmm13, %xmm8
    movsd c_one(%rip), %xmm9
    subsd %xmm13, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8                 /* l */

    /* ---- extrema fix ---- */
    movsd %xmm12, %xmm9
    subsd %xmm2, %xmm9                 /* r - s2 */
    movsd %xmm2, %xmm10
    subsd %xmm8, %xmm10                /* s2 - l */
    mulsd %xmm10, %xmm9
    ucomisd c_zero(%rip), %xmm9
    jbe .Lfixup
    movsd %xmm12, (%r10,%rcx,8)
    movsd %xmm8, (%r9,%rcx,8)
    jmp .Lkdone
.Lfixup:
    movsd %xmm2, (%r10,%rcx,8)
    movsd %xmm2, (%r9,%rcx,8)
.Lkdone:
    incl %ecx
    cmp $7, %ecx
    jb .Lkk

    /* ---- floor density and pressure ---- */
    movsd (%r9), %xmm0
    maxsd SC_SMALLD(%rsp), %xmm0
    movsd %xmm0, (%r9)
    movsd 32(%r9), %xmm0
    maxsd SC_SMALLP(%rsp), %xmm0
    movsd %xmm0, 32(%r9)
    movsd (%r10), %xmm0
    maxsd SC_SMALLD(%rsp), %xmm0
    movsd %xmm0, (%r10)
    movsd 32(%r10), %xmm0
    maxsd SC_SMALLP(%rsp), %xmm0
    movsd %xmm0, 32(%r10)

    incq %r15
    cmpq %r8, %r15
    jb .Lstate

    /* ============================================================
     * 3./4.  Riemann flux + artificial viscosity,  f = 0 .. n
     * ============================================================ */
    movq SC_RIGHT(%rsp), %r11          /* right[f-1] */
    movq SC_LEFT(%rsp), %r8            /* left[f] = 56(%r8) */
    movq SC_FLUX(%rsp), %r15
    movq SC_SHOCK(%rsp), %r14
    movq SC_Q(%rsp), %r13
    addq $168, %r13                    /* cell f-1 (f = 0) */
    xorl %r12d, %r12d
.Lface:
    leaq 56(%r8), %r10                 /* R = left[f] */

    /* ---- degenerate state test ---- */
    movsd (%r11), %xmm0
    ucomisd c_zero(%rip), %xmm0
    jbe .Lctp1
    ucomisd SC_TINY(%rsp), %xmm0
    jb .Lzero
.Lctp1:
    movsd (%r10), %xmm0
    ucomisd c_zero(%rip), %xmm0
    jbe .Lctp2
    ucomisd SC_TINY(%rsp), %xmm0
    jb .Lzero
.Lctp2:
    movsd 32(%r11), %xmm0
    ucomisd c_zero(%rip), %xmm0
    jbe .Lctp3
    ucomisd SC_TINY(%rsp), %xmm0
    jb .Lzero
.Lctp3:
    movsd 32(%r10), %xmm0
    ucomisd c_zero(%rip), %xmm0
    jbe .Lctp4
    ucomisd SC_TINY(%rsp), %xmm0
    jb .Lzero
.Lctp4:

    /* ---- signal speeds ---- */
    movsd 40(%r11), %xmm0
    mulsd 32(%r11), %xmm0
    divsd (%r11), %xmm0
    sqrtsd %xmm0, %xmm7                /* c_L */
    movsd 40(%r10), %xmm0
    mulsd 32(%r10), %xmm0
    divsd (%r10), %xmm0
    sqrtsd %xmm0, %xmm8                /* c_R */

    movsd 8(%r11), %xmm0
    subsd %xmm7, %xmm0
    movsd 8(%r10), %xmm1
    subsd %xmm8, %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, SC_SL(%rsp)           /* SL */
    movsd 8(%r11), %xmm0
    addsd %xmm7, %xmm0
    movsd 8(%r10), %xmm1
    addsd %xmm8, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, SC_SR(%rsp)           /* SR */

    /* ---- U and F for both face states ---- */
    movq %r11, %rsi
    leaq SC_UL(%rsp), %rdi
    leaq SC_FL(%rsp), %rdx
    movl $2, %ebx
.Luf:
    movsd (%rsi), %xmm0                /* rho */
    movsd 8(%rsi), %xmm1               /* u */
    movsd 16(%rsi), %xmm2              /* v */
    movsd 24(%rsi), %xmm3              /* w */
    movsd 32(%rsi), %xmm4              /* p */
    movsd 48(%rsi), %xmm5              /* re */

    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    mulsd c_half(%rip), %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm5, %xmm6                 /* E */

    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7                 /* rho*u */
    movsd %xmm0, %xmm8
    mulsd %xmm2, %xmm8                 /* rho*v */
    movsd %xmm0, %xmm9
    mulsd %xmm3, %xmm9                 /* rho*w */

    movsd %xmm0, (%rdi)
    movsd %xmm7, 8(%rdi)
    movsd %xmm8, 16(%rdi)
    movsd %xmm9, 24(%rdi)
    movsd %xmm6, 32(%rdi)

    movsd %xmm7, (%rdx)                /* rho*u */
    movsd %xmm7, %xmm10
    mulsd %xmm1, %xmm10
    addsd %xmm4, %xmm10
    movsd %xmm10, 8(%rdx)              /* rho*u*u + p */
    movsd %xmm8, %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm10, 16(%rdx)             /* rho*u*v */
    movsd %xmm9, %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm10, 24(%rdx)             /* rho*u*w */
    addsd %xmm4, %xmm6                 /* E + p */
    mulsd %xmm1, %xmm6
    movsd %xmm6, 32(%rdx)              /* (E+p)*u */

    decl %ebx
    jz .Lufend
    movq %r10, %rsi
    leaq SC_UR(%rsp), %rdi
    leaq SC_FR(%rsp), %rdx
    jmp .Luf
.Lufend:

    /* ---- dispatch ---- */
    cmpq $0, SC_HYBRID(%rsp)
    je .Lriem
    movq (%r14), %rax
    orq 8(%r14), %rax
    jne .Lhll
.Lriem:
    movsd SC_SL(%rsp), %xmm0
    ucomisd c_zero(%rip), %xmm0
    jae .LcopyL

    /* ---- HLLC-type quasistate solve ---- */
.Lhllc:
    movsd SC_SL(%rsp), %xmm0
    subsd 8(%r11), %xmm0               /* SL - u_L */
    movsd SC_SR(%rsp), %xmm1
    subsd 8(%r10), %xmm1               /* SR - u_R */
    movsd SC_UR+8(%rsp), %xmm2
    mulsd %xmm1, %xmm2
    movsd SC_UL+8(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm2
    addsd 32(%r11), %xmm2
    subsd 32(%r10), %xmm2              /* numerator */
    movsd SC_UR(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    movsd SC_UL(%rsp), %xmm5
    mulsd %xmm0, %xmm5
    subsd %xmm5, %xmm4                 /* denominator */
    movsd %xmm2, %xmm6
    divsd %xmm4, %xmm6                 /* qs */
    movsd %xmm6, SC_QS(%rsp)

    movsd SC_UL(%rsp), %xmm7
    mulsd %xmm0, %xmm7
    movsd %xmm6, %xmm8
    subsd 8(%r11), %xmm8
    mulsd %xmm8, %xmm7
    addsd 32(%r11), %xmm7              /* ps */
    movsd %xmm7, SC_PS(%rsp)

    ucomisd c_zero(%rip), %xmm6
    jae .LkL
    movsd SC_SR(%rsp), %xmm0
    ucomisd c_zero(%rip), %xmm0
    jb .LcopyR
.LkR:
    movq %r10, %rdx
    leaq SC_UR(%rsp), %rsi
    leaq SC_FR(%rsp), %rdi
    movsd SC_SR(%rsp), %xmm13
    jmp .Lus
.LkL:
    movq %r11, %rdx
    leaq SC_UL(%rsp), %rsi
    leaq SC_FL(%rsp), %rdi
    movsd SC_SL(%rsp), %xmm13
.Lus:
    movsd %xmm13, %xmm0
    subsd 8(%rdx), %xmm0               /* S - u_K */
    movsd %xmm13, %xmm1
    subsd SC_QS(%rsp), %xmm1           /* d = S - qs */

    movsd (%rsi), %xmm2
    mulsd %xmm0, %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, SC_W(%rsp)            /* Us0 */
    movsd %xmm2, %xmm3
    mulsd SC_QS(%rsp), %xmm3
    movsd %xmm3, SC_W+8(%rsp)          /* Us1 */
    movsd (%rsi), %xmm4
    mulsd 16(%rdx), %xmm4
    mulsd %xmm0, %xmm4
    divsd %xmm1, %xmm4
    movsd %xmm4, SC_W+16(%rsp)         /* Us2 */
    movsd (%rsi), %xmm5
    mulsd 24(%rdx), %xmm5
    mulsd %xmm0, %xmm5
    divsd %xmm1, %xmm5
    movsd %xmm5, SC_W+24(%rsp)         /* Us3 */
    movsd 32(%rsi), %xmm6
    mulsd %xmm0, %xmm6
    divsd %xmm1, %xmm6
    movsd SC_PS(%rsp), %xmm7
    mulsd SC_QS(%rsp), %xmm7
    movsd 32(%rdx), %xmm8
    mulsd 8(%rdx), %xmm8
    subsd %xmm8, %xmm7
    divsd %xmm1, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, SC_W+32(%rsp)         /* Us4 */

    xorl %ecx, %ecx
.Lful:
    movsd SC_W(%rsp,%rcx,8), %xmm0
    subsd (%rsi,%rcx,8), %xmm0
    mulsd %xmm13, %xmm0
    addsd (%rdi,%rcx,8), %xmm0
    movsd %xmm0, SC_OUT(%rsp,%rcx,8)
    incl %ecx
    cmp $5, %ecx
    jb .Lful
    jmp .Lvisc

    /* ---- HLL flux (hybrid, marked shock) ---- */
.Lhll:
    movsd SC_SL(%rsp), %xmm0
    ucomisd c_zero(%rip), %xmm0
    ja .LcopyL
    movsd SC_SR(%rsp), %xmm0
    ucomisd c_zero(%rip), %xmm0
    jb .LcopyR
    movsd SC_SR(%rsp), %xmm10
    movsd SC_SL(%rsp), %xmm11
    movsd %xmm10, %xmm12
    subsd %xmm11, %xmm12               /* SR - SL */
    movsd %xmm10, %xmm13
    mulsd %xmm11, %xmm13               /* SR*SL */
    xorl %ecx, %ecx
.Lhlll:
    movsd SC_FL(%rsp,%rcx,8), %xmm0
    mulsd %xmm10, %xmm0
    movsd SC_FR(%rsp,%rcx,8), %xmm1
    mulsd %xmm11, %xmm1
    subsd %xmm1, %xmm0
    movsd SC_UR(%rsp,%rcx,8), %xmm1
    subsd SC_UL(%rsp,%rcx,8), %xmm1
    mulsd %xmm13, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, SC_OUT(%rsp,%rcx,8)
    incl %ecx
    cmp $5, %ecx
    jb .Lhlll
    jmp .Lvisc

    /* ---- one sided fluxes ---- */
.LcopyL:
    leaq SC_FL(%rsp), %rsi
    jmp .Lcopy
.LcopyR:
    leaq SC_FR(%rsp), %rsi
.Lcopy:
    xorl %ecx, %ecx
.Lcopyl:
    movsd (%rsi,%rcx,8), %xmm0
    movsd %xmm0, SC_OUT(%rsp,%rcx,8)
    incl %ecx
    cmp $5, %ecx
    jb .Lcopyl
    jmp .Lvisc

    /* ---- degenerate flux ---- */
.Lzero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, SC_OUT(%rsp)
    movsd %xmm0, SC_OUT+8(%rsp)
    movsd %xmm0, SC_OUT+16(%rsp)
    movsd %xmm0, SC_OUT+24(%rsp)
    movsd %xmm0, SC_OUT+32(%rsp)

    /* ---- artificial viscosity (added to every flux) ---- */
.Lvisc:
    movq %r13, %rsi                    /* cell f-1 */
    leaq SC_CA(%rsp), %rdi
    movl $2, %ebx
.Lcv:
    movsd (%rsi), %xmm0                /* rho */
    movsd 8(%rsi), %xmm1               /* u */
    movsd 16(%rsi), %xmm2              /* v */
    movsd 24(%rsi), %xmm3              /* w */
    movsd 48(%rsi), %xmm5              /* re */
    movsd %xmm0, (%rdi)
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 8(%rdi)
    movsd %xmm0, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 16(%rdi)
    movsd %xmm0, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 24(%rdi)
    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    mulsd c_half(%rip), %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, 32(%rdi)
    decl %ebx
    jz .Lcvend
    leaq 56(%rsi), %rsi                /* cell f */
    leaq SC_CB(%rsp), %rdi
    jmp .Lcv
.Lcvend:
    movsd 8(%r13), %xmm0               /* u_A */
    subsd 64(%r13), %xmm0              /* u_A - u_B */
    maxsd c_zero(%rip), %xmm0
    mulsd SC_CVISC(%rsp), %xmm0        /* nu */

    xorl %ecx, %ecx
.Lviscl:
    movsd SC_CA(%rsp,%rcx,8), %xmm1
    subsd SC_CB(%rsp,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd SC_OUT(%rsp,%rcx,8), %xmm1
    movsd %xmm1, (%r15,%rcx,8)
    incl %ecx
    cmp $5, %ecx
    jb .Lviscl

    incq %r12
    addq $56, %r11
    addq $56, %r8
    addq $56, %r13
    addq $40, %r15
    addq $8, %r14
    cmpq SC_N(%rsp), %r12
    jbe .Lface

    /* ---- epilogue ---- */
    addq SC_FSIZE(%rsp), %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .align 16
c_abs:   .quad 0x7fffffffffffffff
         .quad 0x7fffffffffffffff
    .align 8
c_zero:  .double 0.0
c_one:   .double 1.0
c_half:  .double 0.5
c_quart: .double 0.25
c_two:   .double 2.0
c_five:  .double 5.0
c_six:   .double 6.0
c_seven: .double 7.0
c_eleven:.double 11.0
c_010:   .double 0.1
c_030:   .double 0.3
c_060:   .double 0.6
c_075:   .double 0.75
c_085:   .double 0.85
c_xmin:  .double 1e-99
c_eps:   .double 1e-36
/* 13/12, correctly rounded */
c_1312:  .quad 0x3FF1555555555555

    .section .note.GNU-stack,"",@progbits
