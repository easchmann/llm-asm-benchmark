/*
 * spark_faceflux
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux);
 *
 * x86-64 System V, GNU assembler, AT&T syntax, SSE2 only.
 *
 * Frame (offsets from %rsp):
 *   scratch area of 576 bytes, then flat[n+2], left[n+2][7], right[n+2][7].
 */

    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

    .equ SC_TINY,   0
    .equ SC_SMALLD, 8
    .equ SC_SMALLP, 16
    .equ SC_CVISC,  24
    .equ SC_HYBRID, 32
    .equ SC_N,      40
    .equ SC_Q,      48
    .equ SC_SHOCK,  56
    .equ SC_FLUX,   64
    .equ SC_FLAT,   72
    .equ SC_LEFT,   80
    .equ SC_RIGHT,  88
    .equ SC_N2,     96
    .equ SC_B1,     104
    .equ SC_B2,     112
    .equ SC_B3,     120
    .equ SC_C1,     128
    .equ SC_C2,     136
    .equ SC_C3,     144
    .equ SC_SL,     160
    .equ SC_SR,     168
    .equ SC_QS,     176
    .equ SC_PS,     184
    .equ SC_UL,     240
    .equ SC_UR,     280
    .equ SC_FL,     320
    .equ SC_FR,     360
    .equ SC_OUT,    400
    .equ SC_US,     440
    .equ SC_SIZE,   528
    .equ SC_SP,     576

spark_faceflux:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* ---- allocate frame : 576 + 120*(n+2), rounded up to 16 ---- */
    lea 2(%rdi), %r11                  /* n2 = n+2 */
    imul $120, %r11, %rax
    add $(SC_SP + 15), %rax
    and $-16, %rax
    sub %rax, %rsp
    mov %rax, SC_SIZE(%rsp)

    mov %rdi, SC_N(%rsp)
    mov %rsi, SC_Q(%rsp)
    mov %rdx, SC_SHOCK(%rsp)
    mov %rcx, SC_HYBRID(%rsp)
    mov %r8, SC_FLUX(%rsp)
    mov %r11, SC_N2(%rsp)
    movsd %xmm0, SC_TINY(%rsp)
    movsd %xmm1, SC_SMALLD(%rsp)
    movsd %xmm2, SC_SMALLP(%rsp)
    movsd %xmm3, SC_CVISC(%rsp)

    mov %rsp, %rax
    add $SC_SP, %rax                   /* flat base */
    mov %rax, SC_FLAT(%rsp)
    mov %r11, %rcx
    shl $3, %rcx                       /* 8*n2 */
    lea (%rax,%rcx), %rdx
    mov %rdx, SC_LEFT(%rsp)            /* flat + 8*n2 */
    lea (%rax,%rcx,8), %rdx
    mov %rdx, SC_RIGHT(%rsp)           /* flat + 64*n2 */

    /* ============================================================
     * 1.  flattening coefficients   flat[c], c = -1 .. n
     * ============================================================ */
    mov SC_FLAT(%rsp), %r14
    mov SC_Q(%rsp), %r13
    mov SC_N2(%rsp), %r15
    xor %r12d, %r12d                   /* cidx = c+1 */
.Lflat:
    lea 2(%r12), %r11                  /* j = c-1  ->  56*(j+4) = 56*(cidx+2) */
    imul $56, %r11, %r11
    add %r13, %r11
    movsd c_one(%rip), %xmm12          /* m = 1 */
    mov $3, %ebx                       /* j = c-1, c, c+1 */
.Lflatj:
    movsd 88(%r11), %xmm0               /* p[j+1] */
    subsd -24(%r11), %xmm0              /* p[j+1]-p[j-1] */
    andpd c_abs(%rip), %xmm0            /* d1 */
    movsd 144(%r11), %xmm1              /* p[j+2] */
    subsd -80(%r11), %xmm1              /* p[j+2]-p[j-2] */
    andpd c_abs(%rip), %xmm1            /* d2 */
    movsd c_xmin(%rip), %xmm2
    maxsd %xmm1, %xmm2                  /* max(d2,1e-99) */
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3                  /* beta */
    movsd 40(%r11), %xmm4               /* gamma[j] */
    mulsd 32(%r11), %xmm4               /* * p[j] */
    divsd %xmm4, %xmm0                  /* z */
    movsd c_085(%rip), %xmm5
    subsd %xmm3, %xmm5
    divsd c_010(%rip), %xmm5
    minsd c_one(%rip), %xmm5
    maxsd c_zero(%rip), %xmm5           /* g */
    movsd 64(%r11), %xmm6               /* u[j+1] */
    comisd -48(%r11), %xmm6             /* ? u[j-1] */
    jae .Lflatnc
    movsd c_075(%rip), %xmm7
    subsd %xmm0, %xmm7                  /* 0.75 - z */
    divsd c_050(%rip), %xmm7
    minsd c_one(%rip), %xmm7
    maxsd %xmm7, %xmm5                  /* g = max(g, ...) */
    jmp .Lflatap
.Lflatnc:
    movsd c_one(%rip), %xmm5            /* g = 1 */
.Lflatap:
    minsd %xmm5, %xmm12                 /* m = min(m,g) */
    add $56, %r11
    dec %ebx
    jnz .Lflatj
    movsd %xmm12, (%r14,%r12,8)
    inc %r12
    cmp %r15, %r12
    jb .Lflat

    /* ============================================================
     * 2.  WENO face states  left[c][k], right[c][k]
     * ============================================================ */
    mov SC_Q(%rsp), %r13
    mov SC_FLAT(%rsp), %r14
    mov SC_LEFT(%rsp), %rbx
    mov SC_RIGHT(%rsp), %r12
    mov SC_N2(%rsp), %r8
    xor %r15d, %r15d
.Lstate:
    lea 1(%r15), %r11                  /* cell c-2 : 56*(cidx+1) */
    imul $56, %r11, %r11
    add %r13, %r11
    movsd (%r14,%r15,8), %xmm13        /* flat[c] */
    mov %r15, %r9
    imul $56, %r15, %r10
    imul $56, %r9, %r9
    add %rbx, %r9                      /* left[c]  */
    add %r12, %r10                     /* right[c] */
    xor %ecx, %ecx
.Lkk:
    movsd (%r11,%rcx,8), %xmm0         /* s0 */
    movsd 56(%r11,%rcx,8), %xmm1       /* s1 */
    movsd 112(%r11,%rcx,8), %xmm2      /* s2 */
    movsd 168(%r11,%rcx,8), %xmm3      /* s3 */
    movsd 224(%r11,%rcx,8), %xmm4      /* s4 */

    movsd %xmm1, %xmm5
    addsd %xmm1, %xmm5                 /* 2 s1 */
    movsd %xmm5, %xmm6
    addsd %xmm5, %xmm6                 /* 4 s1 */
    movsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm2, %xmm7                 /* 3 s2 */

    movsd %xmm0, %xmm8
    subsd %xmm5, %xmm8
    addsd %xmm2, %xmm8                 /* t1 */
    movsd %xmm0, %xmm9
    subsd %xmm6, %xmm9
    addsd %xmm7, %xmm9                 /* t2 */
    mulsd %xmm8, %xmm8
    mulsd c_1312(%rip), %xmm8
    mulsd %xmm9, %xmm9
    mulsd c_quart(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, SC_B1(%rsp)

    movsd %xmm2, %xmm5
    addsd %xmm2, %xmm5                 /* 2 s2 */
    movsd %xmm1, %xmm8
    subsd %xmm5, %xmm8
    addsd %xmm3, %xmm8                 /* u1 */
    movsd %xmm1, %xmm9
    subsd %xmm3, %xmm9                 /* u2 */
    mulsd %xmm8, %xmm8
    mulsd c_1312(%rip), %xmm8
    mulsd %xmm9, %xmm9
    mulsd c_quart(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, SC_B2(%rsp)

    movsd %xmm3, %xmm5
    addsd %xmm3, %xmm5                 /* 2 s3 */
    movsd %xmm5, %xmm6
    addsd %xmm5, %xmm6                 /* 4 s3 */
    movsd %xmm2, %xmm8
    subsd %xmm5, %xmm8
    addsd %xmm4, %xmm8                 /* v1 */
    movsd %xmm7, %xmm9                 /* 3 s2 */
    subsd %xmm6, %xmm9
    addsd %xmm4, %xmm9                 /* v2 */
    mulsd %xmm8, %xmm8
    mulsd c_1312(%rip), %xmm8
    mulsd %xmm9, %xmm9
    mulsd c_quart(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, SC_B3(%rsp)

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

    /* ---- right (d = 0.1, 0.6, 0.3) ---- */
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

    /* ---- left (d = 0.3, 0.6, 0.1) ---- */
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

    /* ---- blend with flattening ---- */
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

    movsd %xmm12, %xmm9
    subsd %xmm2, %xmm9
    movsd %xmm2, %xmm10
    subsd %xmm8, %xmm10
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
    inc %ecx
    cmp $7, %ecx
    jb .Lkk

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

    inc %r15
    cmp %r8, %r15
    jb .Lstate

    /* ============================================================
     * 3./4.  Riemann flux + artificial viscosity, faces 0..n
     * ============================================================ */
    mov SC_RIGHT(%rsp), %r11           /* L = right[f-1] */
    mov SC_LEFT(%rsp), %r8             /* R = left[f]    */
    mov SC_FLUX(%rsp), %r15
    mov SC_SHOCK(%rsp), %r14
    mov SC_Q(%rsp), %r13
    add $168, %r13                     /* cell f-1 */
    xor %r12d, %r12d
.Lface:
    lea 56(%r8), %r10                  /* R state */

    /* degenerate state test */
    movsd (%r11), %xmm0
    ucomisd SC_TINY(%rsp), %xmm0
    jb .Lzero
    movsd (%r10), %xmm0
    ucomisd SC_TINY(%rsp), %xmm0
    jb .Lzero
    movsd 32(%r11), %xmm0
    ucomisd SC_TINY(%rsp), %xmm0
    jb .Lzero
    movsd 32(%r10), %xmm0
    ucomisd SC_TINY(%rsp), %xmm0
    jb .Lzero

    /* sound speeds */
    movsd 40(%r11), %xmm0
    mulsd 32(%r11), %xmm0
    divsd (%r11), %xmm0
    sqrtsd %xmm0, %xmm7
    movsd 40(%r10), %xmm0
    mulsd 32(%r10), %xmm0
    divsd (%r10), %xmm0
    sqrtsd %xmm0, %xmm8

    movsd 8(%r11), %xmm0
    subsd %xmm7, %xmm0
    movsd 8(%r10), %xmm1
    subsd %xmm8, %xmm1
    movsd %xmm0, %xmm2
    minsd %xmm1, %xmm2
    movsd %xmm2, SC_SL(%rsp)
    movsd 8(%r11), %xmm0
    addsd %xmm7, %xmm0
    movsd 8(%r10), %xmm1
    addsd %xmm8, %xmm1
    movsd %xmm0, %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, SC_SR(%rsp)

    /* U_L , F_L */
    movsd (%r11), %xmm0
    movsd 8(%r11), %xmm1
    movsd 16(%r11), %xmm2
    movsd 24(%r11), %xmm3
    movsd 32(%r11), %xmm4
    movsd 48(%r11), %xmm5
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
    addsd %xmm5, %xmm6                 /* E_L */
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7                 /* rho*u */
    movsd %xmm0, SC_UL(%rsp)
    movsd %xmm7, SC_UL+8(%rsp)
    movsd %xmm2, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm8, SC_UL+16(%rsp)
    movsd %xmm3, %xmm9
    mulsd %xmm7, %xmm9
    movsd %xmm9, SC_UL+24(%rsp)
    movsd %xmm6, SC_UL+32(%rsp)
    movsd %xmm7, SC_FL(%rsp)
    movsd %xmm7, %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm4, %xmm8
    movsd %xmm8, SC_FL+8(%rsp)
    movsd SC_UL+16(%rsp), %xmm8
    movsd %xmm8, SC_FL+16(%rsp)
    movsd SC_UL+24(%rsp), %xmm8
    movsd %xmm8, SC_FL+24(%rsp)
    movsd %xmm6, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, SC_FL+32(%rsp)

    /* U_R , F_R */
    movsd (%r10), %xmm0
    movsd 8(%r10), %xmm1
    movsd 16(%r10), %xmm2
    movsd 24(%r10), %xmm3
    movsd 32(%r10), %xmm4
    movsd 48(%r10), %xmm5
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
    addsd %xmm5, %xmm6                 /* E_R */
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm0, SC_UR(%rsp)
    movsd %xmm7, SC_UR+8(%rsp)
    movsd %xmm2, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm8, SC_UR+16(%rsp)
    movsd %xmm3, %xmm9
    mulsd %xmm7, %xmm9
    movsd %xmm9, SC_UR+24(%rsp)
    movsd %xmm6, SC_UR+32(%rsp)
    movsd %xmm7, SC_FR(%rsp)
    movsd %xmm7, %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm4, %xmm8
    movsd %xmm8, SC_FR+8(%rsp)
    movsd SC_UR+16(%rsp), %xmm8
    movsd %xmm8, SC_FR+16(%rsp)
    movsd SC_UR+24(%rsp), %xmm8
    movsd %xmm8, SC_FR+24(%rsp)
    movsd %xmm6, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, SC_FR+32(%rsp)

    /* dispatch */
    cmpq $0, SC_HYBRID(%rsp)
    je .Lriem
    mov (%r14), %rax
    or 8(%r14), %rax
    jne .Lhll
.Lriem:
    movsd SC_SL(%rsp), %xmm0
    ucomisd c_zero(%rip), %xmm0
    jae .LcopyL

    /* ---- HLLC-like quasistate correction ---- */
.Lhllc:
    movsd SC_SL(%rsp), %xmm0
    subsd 8(%r11), %xmm0               /* tL = SL - u_L */
    movsd SC_SR(%rsp), %xmm1
    subsd 8(%r10), %xmm1               /* tR = SR - u_R */
    movsd SC_UR+8(%rsp), %xmm2
    mulsd %xmm1, %xmm2
    movsd SC_UL+8(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm2
    addsd 32(%r11), %xmm2
    subsd 32(%r10), %xmm2              /* num */
    movsd SC_UR(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    movsd SC_UL(%rsp), %xmm5
    mulsd %xmm0, %xmm5
    subsd %xmm5, %xmm4                 /* den */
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
    lea SC_UR(%rsp), %rsi
    lea SC_FR(%rsp), %rdi
    mov %r10, %rdx
    movsd SC_SR(%rsp), %xmm13
    jmp .Lus
.LkL:
    lea SC_UL(%rsp), %rsi
    lea SC_FL(%rsp), %rdi
    mov %r11, %rdx
    movsd SC_SL(%rsp), %xmm13
.Lus:
    movsd %xmm13, %xmm0
    subsd 8(%rdx), %xmm0               /* S - u_K */
    movsd %xmm13, %xmm1
    subsd SC_QS(%rsp), %xmm1           /* d */
    movsd (%rsi), %xmm2
    mulsd %xmm0, %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, SC_US(%rsp)
    movsd %xmm2, %xmm3
    mulsd SC_QS(%rsp), %xmm3
    movsd %xmm3, SC_US+8(%rsp)
    movsd (%rsi), %xmm4
    mulsd 16(%rdx), %xmm4
    mulsd %xmm0, %xmm4
    divsd %xmm1, %xmm4
    movsd %xmm4, SC_US+16(%rsp)
    movsd (%rsi), %xmm5
    mulsd 24(%rdx), %xmm5
    mulsd %xmm0, %xmm5
    divsd %xmm1, %xmm5
    movsd %xmm5, SC_US+24(%rsp)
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
    movsd %xmm6, SC_US+32(%rsp)

    xor %ecx, %ecx
.Lful:
    movsd SC_US(%rsp,%rcx,8), %xmm0
    subsd (%rsi,%rcx,8), %xmm0
    mulsd %xmm13, %xmm0
    addsd (%rdi,%rcx,8), %xmm0
    movsd %xmm0, SC_OUT(%rsp,%rcx,8)
    inc %ecx
    cmp $5, %ecx
    jb .Lful
    jmp .Lvisc

    /* ---- HLL (hybrid + shock) ---- */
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
    subsd %xmm11, %xmm12
    movsd %xmm10, %xmm13
    mulsd %xmm11, %xmm13
    xor %ecx, %ecx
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
    inc %ecx
    cmp $5, %ecx
    jb .Lhlll
    jmp .Lvisc

    /* ---- one sided ---- */
.LcopyL:
    lea SC_FL(%rsp), %rsi
    jmp .Lcopy
.LcopyR:
    lea SC_FR(%rsp), %rsi
.Lcopy:
    xor %ecx, %ecx
.Lcopyl:
    movsd (%rsi,%rcx,8), %xmm0
    movsd %xmm0, SC_OUT(%rsp,%rcx,8)
    inc %ecx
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

    /* ---- artificial viscosity ---- */
.Lvisc:
    movsd (%r13), %xmm0
    movsd 8(%r13), %xmm1
    movsd 16(%r13), %xmm2
    movsd 24(%r13), %xmm3
    movsd 48(%r13), %xmm4
    movsd %xmm0, SC_US(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, SC_US+8(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, SC_US+16(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, SC_US+24(%rsp)
    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    mulsd c_half(%rip), %xmm5
    mulsd %xmm0, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, SC_US+32(%rsp)

    movsd 56(%r13), %xmm0
    movsd 64(%r13), %xmm1
    movsd 72(%r13), %xmm2
    movsd 80(%r13), %xmm3
    movsd 104(%r13), %xmm4
    movsd %xmm0, SC_FL(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, SC_FL+8(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, SC_FL+16(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, SC_FL+24(%rsp)
    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    mulsd c_half(%rip), %xmm5
    mulsd %xmm0, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, SC_FL+32(%rsp)

    movsd 8(%r13), %xmm0
    subsd 64(%r13), %xmm0
    maxsd c_zero(%rip), %xmm0
    mulsd SC_CVISC(%rsp), %xmm0        /* nu */

    xor %ecx, %ecx
.Lviscl:
    movsd SC_US(%rsp,%rcx,8), %xmm1
    subsd SC_FL(%rsp,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd SC_OUT(%rsp,%rcx,8), %xmm1
    movsd %xmm1, (%r15,%rcx,8)
    inc %ecx
    cmp $5, %ecx
    jb .Lviscl

    inc %r12
    add $56, %r11
    add $56, %r8
    add $56, %r13
    add $40, %r15
    add $8, %r14
    cmp SC_N(%rsp), %r12
    jbe .Lface

    /* ---- epilogue ---- */
    add SC_SIZE(%rsp), %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .section .rodata
    .align 16
c_abs:  .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
    .align 8
c_zero: .double 0.0
c_one:  .double 1.0
c_half: .double 0.5
c_xmin: .double 1e-99
c_eps:  .double 1e-36
c_085:  .double 0.85
c_075:  .double 0.75
c_010:  .double 0.1
c_050:  .double 0.5
c_030:  .double 0.3
c_060:  .double 0.6
c_1312: .double 13.0/12.0
c_quart:.double 0.25
c_two:  .double 2.0
c_five: .double 5.0
c_six:  .double 6.0
c_seven:.double 7.0
c_eleven:.double 11.0
