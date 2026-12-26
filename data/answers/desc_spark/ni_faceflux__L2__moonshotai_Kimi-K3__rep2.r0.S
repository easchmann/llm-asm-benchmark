```asm
    .text
    .p2align 4

/* ---------------------------------------------------------------------- */
/* Pressure flattening coefficient for the cell whose variable-0 word is  */
/* at (%base).  The resulting f_C is stored at outoff(%rsp).              */
/* ---------------------------------------------------------------------- */
    .macro FLATTEN base,outoff
    movsd    88(\base), %xmm4
    subsd   -24(\base), %xmm4
    andpd   .LC_absmask(%rip), %xmm4      /* Delta p */

    movsd   144(\base), %xmm5
    subsd   -80(\base), %xmm5
    andpd   .LC_absmask(%rip), %xmm5
    maxsd   .LC_eta(%rip), %xmm5          /* denominator */

    movapd  %xmm4, %xmm6
    divsd   %xmm5, %xmm6                  /* b */

    movsd   .LC_0_85(%rip), %xmm7
    subsd   %xmm6, %xmm7
    divsd   .LC_0_10(%rip), %xmm7
    xorpd   %xmm8, %xmm8
    maxsd   %xmm8, %xmm7
    minsd   .LC_one(%rip), %xmm7          /* a */

    movsd   32(\base), %xmm5
    mulsd   40(\base), %xmm5              /* gamma*p */
    movapd  %xmm4, %xmm6
    divsd   %xmm5, %xmm6                  /* Z */

    movsd   8(\base), %xmm0
    ucomisd 64(\base), %xmm0
    ja      1f

    movsd   .LC_one(%rip), %xmm7
    jmp     2f

1:
    movsd   .LC_0_75(%rip), %xmm5
    subsd   %xmm6, %xmm5
    divsd   .LC_half(%rip), %xmm5
    minsd   .LC_one(%rip), %xmm5
    maxsd   %xmm5, %xmm7                  /* max(a, second) */

2:
    movsd   %xmm7, \outoff(%rsp)
    .endm

/* ---------------------------------------------------------------------- */
/* Reconstruct all seven variables for one cell.                          */
/* Output plusoff[] is Q+_C and minusoff[] is Q-_C.                       */
/* ---------------------------------------------------------------------- */
    .macro RECON base,foffset,plusoff,minusoff
    xorl    %ecx, %ecx
1:
    movsd   -112(\base,%rcx), %xmm0       /* q[-2] */
    movsd    -56(\base,%rcx), %xmm1       /* q[-1] */
    movsd      0(\base,%rcx), %xmm2       /* q[ 0] */
    movsd     56(\base,%rcx), %xmm3       /* q[ 1] */
    movsd    112(\base,%rcx), %xmm4       /* q[ 2] */

    /* beta1 */
    movapd  %xmm0, %xmm5
    movapd  %xmm1, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .LC_13_12(%rip), %xmm5

    movapd  %xmm0, %xmm6
    movapd  %xmm1, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7
    subsd   %xmm7, %xmm6
    movapd  %xmm2, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .LC_quarter(%rip), %xmm6
    addsd   %xmm6, %xmm5

    /* beta2 */
    movapd  %xmm1, %xmm6
    movapd  %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .LC_13_12(%rip), %xmm6

    movapd  %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LC_quarter(%rip), %xmm7
    addsd   %xmm7, %xmm6

    /* beta3 */
    movapd  %xmm2, %xmm7
    movapd  %xmm3, %xmm8
    addsd   %xmm8, %xmm8
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LC_13_12(%rip), %xmm7

    movapd  %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8                  /* 3*q0 */
    movapd  %xmm3, %xmm9
    addsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm9                  /* 4*q1 */
    subsd   %xmm9, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .LC_quarter(%rip), %xmm8
    addsd   %xmm8, %xmm7

    /* tau5 */
    movapd  %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    andpd   .LC_absmask(%rip), %xmm8

    /* h_k = 1 + tau5/(beta_k + 1e-36) */
    movapd  %xmm8, %xmm9
    movapd  %xmm5, %xmm10
    addsd   .LC_weno_eps(%rip), %xmm10
    divsd   %xmm10, %xmm9
    addsd   .LC_one(%rip), %xmm9
    movapd  %xmm9, %xmm5

    movapd  %xmm8, %xmm9
    movapd  %xmm6, %xmm10
    addsd   .LC_weno_eps(%rip), %xmm10
    divsd   %xmm10, %xmm9
    addsd   .LC_one(%rip), %xmm9
    movapd  %xmm9, %xmm6

    movapd  %xmm8, %xmm9
    movapd  %xmm7, %xmm10
    addsd   .LC_weno_eps(%rip), %xmm10
    divsd   %xmm10, %xmm9
    addsd   .LC_one(%rip), %xmm9
    movapd  %xmm9, %xmm7

    /* Normalized plus weights: (0.1, 0.6, 0.3). */
    movapd  %xmm5, %xmm9
    mulsd   .LC_g1p(%rip), %xmm9
    movapd  %xmm6, %xmm10
    mulsd   .LC_g2(%rip), %xmm10
    movapd  %xmm7, %xmm11
    mulsd   .LC_g3p(%rip), %xmm11
    movapd  %xmm9, %xmm15
    addsd   %xmm10, %xmm15
    addsd   %xmm11, %xmm15
    divsd   %xmm15, %xmm9
    divsd   %xmm15, %xmm10
    divsd   %xmm15, %xmm11

    /* Normalized minus weights: (0.3, 0.6, 0.1). */
    movapd  %xmm5, %xmm12
    mulsd   .LC_g3p(%rip), %xmm12
    movapd  %xmm6, %xmm13
    mulsd   .LC_g2(%rip), %xmm13
    movapd  %xmm7, %xmm14
    mulsd   .LC_g1p(%rip), %xmm14
    movapd  %xmm12, %xmm15
    addsd   %xmm13, %xmm15
    addsd   %xmm14, %xmm15
    divsd   %xmm15, %xmm12
    divsd   %xmm15, %xmm13
    divsd   %xmm15, %xmm14

    xorpd   %xmm15, %xmm15
    movsd   %xmm15, 272(%rsp)             /* raw plus sum */
    movsd   %xmm15, 280(%rsp)             /* raw minus sum */

    /* P1 and M1 */
    movapd  %xmm0, %xmm15
    mulsd   .LC_one_third(%rip), %xmm15
    movapd  %xmm1, %xmm8
    mulsd   .LC_seven_sixths(%rip), %xmm8
    subsd   %xmm8, %xmm15
    movapd  %xmm2, %xmm8
    mulsd   .LC_eleven_sixths(%rip), %xmm8
    addsd   %xmm8, %xmm15

    movapd  %xmm0, %xmm6
    mulsd   .LC_neg_one_sixth(%rip), %xmm6
    movapd  %xmm1, %xmm8
    mulsd   .LC_five_sixths(%rip), %xmm8
    addsd   %xmm8, %xmm6
    movapd  %xmm2, %xmm8
    mulsd   .LC_one_third(%rip), %xmm8
    addsd   %xmm8, %xmm6

    mulsd   %xmm9, %xmm15
    movsd   272(%rsp), %xmm8
    addsd   %xmm15, %xmm8
    movsd   %xmm8, 272(%rsp)
    mulsd   %xmm12, %xmm6
    movsd   280(%rsp), %xmm8
    addsd   %xmm6, %xmm8
    movsd   %xmm8, 280(%rsp)

    /* P2 and M2 */
    movapd  %xmm1, %xmm15
    mulsd   .LC_neg_one_sixth(%rip), %xmm15
    movapd  %xmm2, %xmm8
    mulsd   .LC_five_sixths(%rip), %xmm8
    addsd   %xmm8, %xmm15
    movapd  %xmm3, %xmm8
    mulsd   .LC_one_third(%rip), %xmm8
    addsd   %xmm8, %xmm15

    movapd  %xmm1, %xmm6
    mulsd   .LC_one_third(%rip), %xmm6
    movapd  %xmm2, %xmm8
    mulsd   .LC_five_sixths(%rip), %xmm8
    addsd   %xmm8, %xmm6
    movapd  %xmm3, %xmm8
    mulsd   .LC_neg_one_sixth(%rip), %xmm8
    addsd   %xmm8, %xmm6

    mulsd   %xmm10, %xmm15
    movsd   272(%rsp), %xmm8
    addsd   %xmm15, %xmm8
    movsd   %xmm8, 272(%rsp)
    mulsd   %xmm13, %xmm6
    movsd   280(%rsp), %xmm8
    addsd   %xmm6, %xmm8
    movsd   %xmm8, 280(%rsp)

    /* P3 and M3 */
    movapd  %xmm2, %xmm15
    mulsd   .LC_one_third(%rip), %xmm15
    movapd  %xmm3, %xmm8
    mulsd   .LC_five_sixths(%rip), %xmm8
    addsd   %xmm8, %xmm15
    movapd  %xmm4, %xmm8
    mulsd   .LC_neg_one_sixth(%rip), %xmm8
    addsd   %xmm8, %xmm15

    movapd  %xmm2, %xmm6
    mulsd   .LC_eleven_sixths(%rip), %xmm6
    movapd  %xmm3, %xmm8
    mulsd   .LC_seven_sixths(%rip), %xmm8
    subsd   %xmm8, %xmm6
    movapd  %xmm4, %xmm8
    mulsd   .LC_one_third(%rip), %xmm8
    addsd   %xmm8, %xmm6

    mulsd   %xmm11, %xmm15
    movsd   272(%rsp), %xmm8
    addsd   %xmm15, %xmm8
    movsd   %xmm8, 272(%rsp)
    mulsd   %xmm14, %xmm6
    movsd   280(%rsp), %xmm8
    addsd   %xmm6, %xmm8
    movsd   %xmm8, 280(%rsp)

    /* f*reconstructed + (1-f)*q0 */
    movsd   272(%rsp), %xmm15
    movsd   \foffset(%rsp), %xmm5
    mulsd   %xmm5, %xmm15
    movsd   .LC_one(%rip), %xmm6
    subsd   \foffset(%rsp), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm15                 /* q+ */

    movsd   280(%rsp), %xmm14
    mulsd   %xmm5, %xmm14
    movsd   .LC_one(%rip), %xmm6
    subsd   \foffset(%rsp), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm14                 /* q- */

    movapd  %xmm15, %xmm8
    subsd   %xmm2, %xmm8
    movapd  %xmm2, %xmm9
    subsd   %xmm14, %xmm9
    mulsd   %xmm9, %xmm8
    xorpd   %xmm9, %xmm9
    ucomisd %xmm9, %xmm8
    jp      2f
    jbe     3f

2:
    movsd   %xmm15, \plusoff(%rsp,%rcx)
    movsd   %xmm14, \minusoff(%rsp,%rcx)
    jmp     4f
3:
    movsd   %xmm2, \plusoff(%rsp,%rcx)
    movsd   %xmm2, \minusoff(%rsp,%rcx)
4:
    addq    $8, %rcx
    cmpq    $56, %rcx
    jb      1b
    .endm

/* Build U_s and F_s from a primitive state. */
    .macro BUILD_SIDE state,uvec,fvec
    movsd    8(\state), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(\state), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(\state), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0                  /* |u|^2 */

    movsd   .LC_half(%rip), %xmm3
    mulsd   (\state), %xmm3
    mulsd   %xmm0, %xmm3
    addsd   48(\state), %xmm3             /* E */

    leaq    \uvec(%rsp), %r11
    movsd   (\state), %xmm4
    mulsd   8(\state), %xmm4              /* rho*u */
    movsd   %xmm4, 0(%r11)
    movsd   %xmm4, 8(%r11)
    movsd   (\state), %xmm5
    mulsd   16(\state), %xmm5
    movsd   %xmm5, 16(%r11)
    movsd   (\state), %xmm6
    mulsd   24(\state), %xmm6
    movsd   %xmm6, 24(%r11)
    movsd   %xmm3, 32(%r11)

    leaq    \fvec(%rsp), %r11
    movsd   %xmm4, 0(%r11)
    movapd  %xmm4, %xmm7
    mulsd   8(\state), %xmm7
    addsd   32(\state), %xmm7
    movsd   %xmm7, 8(%r11)
    movapd  %xmm4, %xmm7
    mulsd   16(\state), %xmm7
    movsd   %xmm7, 16(%r11)
    movapd  %xmm4, %xmm7
    mulsd   24(\state), %xmm7
    movsd   %xmm7, 24(%r11)
    movapd  %xmm3, %xmm7
    addsd   32(\state), %xmm7
    mulsd   8(\state), %xmm7
    movsd   %xmm7, 32(%r11)
    .endm

/* Copy a five-double vector to the final flux slot. */
    .macro COPY_FINAL src
    xorl    %ecx, %ecx
1:
    movsd   \src(%rsp,%rcx), %xmm0
    movsd   %xmm0, 496(%rsp,%rcx)
    addq    $8, %rcx
    cmpq    $40, %rcx
    jb      1b
    .endm

/* Build U*_state into 456(%rsp). */
    .macro BUILD_STAR state,soff,eoff
    movsd   \soff(%rsp), %xmm0
    subsd   8(\state), %xmm0              /* N */
    movsd   \soff(%rsp), %xmm1
    subsd   552(%rsp), %xmm1              /* D */

    movsd   (\state), %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, 456(%rsp)

    movapd  %xmm2, %xmm3
    mulsd   552(%rsp), %xmm3
    movsd   %xmm3, 464(%rsp)

    movsd   (\state), %xmm2
    mulsd   16(\state), %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, 472(%rsp)

    movsd   (\state), %xmm2
    mulsd   24(\state), %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, 480(%rsp)

    leaq    \eoff(%rsp), %r11
    movsd   32(%r11), %xmm2               /* E */
    mulsd   %xmm0, %xmm2
    movsd   600(%rsp), %xmm3              /* p* */
    mulsd   552(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   32(\state), %xmm4
    mulsd   8(\state), %xmm4
    subsd   %xmm4, %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, 488(%rsp)
    .endm

/* final = F + S*(U* - U), componentwise. */
    .macro SELECT_STAR uvec,fvec,soff
    xorl    %ecx, %ecx
1:
    movsd   456(%rsp,%rcx), %xmm0
    subsd   \uvec(%rsp,%rcx), %xmm0
    mulsd   \soff(%rsp), %xmm0
    addsd   \fvec(%rsp,%rcx), %xmm0
    movsd   %xmm0, 496(%rsp,%rcx)
    addq    $8, %rcx
    cmpq    $40, %rcx
    jb      1b
    .endm

/* Jump to the zero-Riemann-flux label if 0 < value < tiny. */
    .macro CHECK_TINY state,off
    movsd   \off(\state), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp      1f
    jbe     1f
    movsd   0(%rsp), %xmm1
    ucomisd %xmm1, %xmm0
    jp      1f
    jb      .Lzero_flux
1:
    .endm

/* ---------------------------------------------------------------------- */

    .globl  ni_faceflux
    .type   ni_faceflux, @function
ni_faceflux:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $616, %rsp

    /* Stack map:
       0 tiny, 8 smalldens, 16 smallpres, 24 cvisc,
       32 f_A, 40 f_B,
       48 Q+_A[7], 104 Q-_A[7], 160 Q+_B[7], 216 Q-_B[7],
       272/280 reconstruction sums, 288 H,
       296 U_L[5], 336 U_R[5], 376 F_L[5], 416 F_R[5],
       456 U*[5], 496 F[5],
       536 S_L, 544 S_R, 552 q*, 560 nu, 600 p*.       */

    movq    %rdi, %rbx                    /* n */
    movq    %rsi, %r12                    /* q */
    movq    %rdx, %r13                    /* shock */
    movq    %rcx, %r14                    /* hybrid */
    movq    %r8,  %r15                    /* flux */
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)

    xorl    %ebp, %ebp                    /* face f */

.Lface_loop:
    /* Cell A=f-1 has base q + 56*(f+2); B is the next cell. */
    movq    %rbp, %r9
    imulq   $56, %r9, %r9
    leaq    112(%r12,%r9), %r9
    leaq    56(%r9), %r10

    FLATTEN %r9, 32
    RECON   %r9, 32, 48, 104
    FLATTEN %r10, 40
    RECON   %r10, 40, 160, 216

    /* State pointers: V_L at 48(%rsp), V_R at 216(%rsp). */
    leaq    48(%rsp), %rsi
    leaq    216(%rsp), %rdi

    /* Clamp face density and pressure. */
    movsd   (%rsi), %xmm0
    maxsd   8(%rsp), %xmm0
    movsd   %xmm0, (%rsi)
    movsd   32(%rsi), %xmm0
    maxsd   16(%rsp), %xmm0
    movsd   %xmm0, 32(%rsi)

    movsd   (%rdi), %xmm0
    maxsd   8(%rsp), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   32(%rdi), %xmm0
    maxsd   16(%rsp), %xmm0
    movsd   %xmm0, 32(%rdi)

    /* H = (shock[f] != 0) || (shock[f+1] != 0). */
    movq    (%r13,%rbp,8), %rax
    orq     8(%r13,%rbp,8), %rax
    setne   %al
    movzbl  %al, %eax
    movq    %rax, 288(%rsp)

    /* Tiny-state tests. */
    CHECK_TINY %rsi, 0
    CHECK_TINY %rsi, 32
    CHECK_TINY %rdi, 0
    CHECK_TINY %rdi, 32

    /* Wave speeds. */
    movsd   40(%rsi), %xmm0
    mulsd   32(%rsi), %xmm0
    divsd   (%rsi), %xmm0
    sqrtsd  %xmm0, %xmm0                  /* c_L */

    movsd   40(%rdi), %xmm2
    mulsd   32(%rdi), %xmm2
    divsd   (%rdi), %xmm2
    sqrtsd  %xmm2, %xmm2                  /* c_R */

    movsd   8(%rsi), %xmm1
    subsd   %xmm0, %xmm1
    movsd   8(%rdi), %xmm3
    subsd   %xmm2, %xmm3
    minsd   %xmm3, %xmm1
    movsd   %xmm1, 536(%rsp)              /* S_L */

    movsd   8(%rsi), %xmm1
    addsd   %xmm0, %xmm1
    movsd   8(%rdi), %xmm3
    addsd   %xmm2, %xmm3
    maxsd   %xmm3, %xmm1
    movsd   %xmm1, 544(%rsp)              /* S_R */

    BUILD_SIDE %rsi, 296, 376             /* U_L, F_L */
    BUILD_SIDE %rdi, 336, 416             /* U_R, F_R */

    testq   %r14, %r14
    jz      .Lhllc_start
    cmpq    $0, 288(%rsp)
    je      .Lhllc_start

    /* Hybrid HLL flux near a marked shock. */
    movsd   536(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp      1f
    ja      .Lhybrid_left
1:
    movsd   544(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp      .Lhybrid_hll
    jb      .Lhybrid_right

.Lhybrid_hll:
    xorl    %ecx, %ecx
2:
    movsd   544(%rsp), %xmm0
    mulsd   376(%rsp,%rcx), %xmm0         /* S_R F_L */
    movsd   536(%rsp), %xmm1
    mulsd   416(%rsp,%rcx), %xmm1         /* S_L F_R */
    subsd   %xmm1, %xmm0
    movsd   544(%rsp), %xmm2
    mulsd   536(%rsp), %xmm2              /* S_R S_L */
    movsd   336(%rsp,%rcx), %xmm3
    subsd   296(%rsp,%rcx), %xmm3         /* U_R-U_L */
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    movsd   544(%rsp), %xmm4
    subsd   536(%rsp), %xmm4
    divsd   %xmm4, %xmm0
    movsd   %xmm0, 496(%rsp,%rcx)
    addq    $8, %rcx
    cmpq    $40, %rcx
    jb      2b
    jmp     .Lapply_viscosity

.Lhybrid_left:
    COPY_FINAL 376
    jmp     .Lapply_viscosity

.Lhybrid_right:
    COPY_FINAL 416
    jmp     .Lapply_viscosity

    /* HLLC Riemann flux. */
.Lhllc_start:
    movsd   536(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp      .Lcompute_qstar
    jae     .Lselect_left

.Lcompute_qstar:
    /* Numerator of q*. */
    movsd   (%rdi), %xmm0
    mulsd   8(%rdi), %xmm0
    movsd   544(%rsp), %xmm1
    subsd   8(%rdi), %xmm1
    mulsd   %xmm1, %xmm0

    movsd   (%rsi), %xmm2
    mulsd   8(%rsi), %xmm2
    movsd   536(%rsp
