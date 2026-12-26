    .equ QSTATE,       0
    .equ FLAT,         8
    .equ S0,          16
    .equ S1,          24
    .equ S2,          32
    .equ S3,          40
    .equ S4,          48
    .equ R1,          56
    .equ R2,          64
    .equ R3,          72
    .equ L1,          80
    .equ L2,          88
    .equ L3,          96
    .equ B1,         104
    .equ B2,         112
    .equ B3,         120
    .equ TAU,        128
    .equ C1,         136
    .equ C2,         144
    .equ C3,         152
    .equ W1,         160
    .equ W2,         168
    .equ W3,         176
    .equ WSUM,       184
    .equ RTMP,       192
    .equ LTMP,       200
    .equ CUR_L,      208
    .equ CUR_R,      264
    .equ PREV_R,     328
    .equ UL,         384
    .equ UR,         424
    .equ FLUX_L,     464
    .equ FLUX_R,     504
    .equ FOUT,       544
    .equ US,         584
    .equ CA,         624
    .equ CB,         664
    .equ CL,         704
    .equ CR,         712
    .equ SL,         720
    .equ SR,         728
    .equ LM,         736
    .equ RM,         744
    .equ QS,         752
    .equ PS,         760
    .equ SS,         768
    .equ NK,         776
    .equ DK,         784
    .equ DENOM,      792
    .equ NU,         800
    .equ TINY,       808
    .equ SMALLDENS,  816
    .equ SMALLPRES,  824
    .equ CVISC,      832
    .equ HYBRID,     840
    .equ LOCAL_SIZE, 864

    .macro MAKE_U base, U
    movsd   0(\base), %xmm0
    movsd   %xmm0, \U+0(%rsp)
    movsd   8(\base), %xmm1
    movsd   16(\base), %xmm2
    movsd   24(\base), %xmm3

    movapd  %xmm0, %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, \U+8(%rsp)

    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4
    movsd   %xmm4, \U+16(%rsp)

    movapd  %xmm0, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, \U+24(%rsp)

    movapd  %xmm1, %xmm4
    mulsd   %xmm1, %xmm4
    movapd  %xmm2, %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    movapd  %xmm3, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4
    mulsd   LC_HALF(%rip), %xmm4
    addsd   48(\base), %xmm4
    movsd   %xmm4, \U+32(%rsp)
    .endm

    .macro MAKE_UF base, U, F
    MAKE_U  \base, \U

    movsd   8(\base), %xmm0

    movsd   \U+0(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, \F+0(%rsp)

    movsd   \U+8(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(\base), %xmm1
    movsd   %xmm1, \F+8(%rsp)

    movsd   \U+16(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, \F+16(%rsp)

    movsd   \U+24(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, \F+24(%rsp)

    movsd   \U+32(%rsp), %xmm1
    addsd   32(\base), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, \F+32(%rsp)
    .endm

    .text
    .globl ni_faceflux
    .type ni_faceflux, @function
ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $LOCAL_SIZE, %rsp

    movq    %rdi, %r14
    movq    %rsi, %rbx
    movq    %rdx, %r12
    movq    %r8, %r13
    movq    %rcx, HYBRID(%rsp)
    movsd   %xmm0, TINY(%rsp)
    movsd   %xmm1, SMALLDENS(%rsp)
    movsd   %xmm2, SMALLPRES(%rsp)
    movsd   %xmm3, CVISC(%rsp)

    movq    %rbx, QSTATE(%rsp)
    movq    $-1, %r15

.Lstate_loop:
    movq    QSTATE(%rsp), %r9

    /* Flattening coefficient for the current cell. */
    movsd   200(%r9), %xmm0
    subsd   88(%r9), %xmm0
    andpd   LC_ABS(%rip), %xmm0

    movsd   256(%r9), %xmm1
    subsd   32(%r9), %xmm1
    andpd   LC_ABS(%rip), %xmm1
    maxsd   LC_E99(%rip), %xmm1

    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    movsd   152(%r9), %xmm3
    mulsd   144(%r9), %xmm3
    movapd  %xmm0, %xmm7
    divsd   %xmm3, %xmm7

    movsd   LC_085(%rip), %xmm4
    subsd   %xmm2, %xmm4
    divsd   LC_010(%rip), %xmm4
    minsd   LC_ONE(%rip), %xmm4
    xorpd   %xmm5, %xmm5
    maxsd   %xmm5, %xmm4

    movsd   LC_ONE(%rip), %xmm6
    movsd   176(%r9), %xmm5
    ucomisd 120(%r9), %xmm5
    jae     .Lflat_done

    movsd   LC_075(%rip), %xmm5
    subsd   %xmm7, %xmm5
    divsd   LC_050(%rip), %xmm5
    minsd   LC_ONE(%rip), %xmm5
    maxsd   %xmm4, %xmm5
    movapd  %xmm5, %xmm6

.Lflat_done:
    minsd   LC_ONE(%rip), %xmm6
    movsd   %xmm6, FLAT(%rsp)

    xorl    %r11d, %r11d

.Lvariable_loop:
    movsd   0(%r9,%r11,1), %xmm0
    movsd   %xmm0, S0(%rsp)
    movsd   56(%r9,%r11,1), %xmm0
    movsd   %xmm0, S1(%rsp)
    movsd   112(%r9,%r11,1), %xmm0
    movsd   %xmm0, S2(%rsp)
    movsd   168(%r9,%r11,1), %xmm0
    movsd   %xmm0, S3(%rsp)
    movsd   224(%r9,%r11,1), %xmm0
    movsd   %xmm0, S4(%rsp)

    /* R1 = (2*s0 - 7*s1 + 11*s2)/6. */
    movsd   S0(%rsp), %xmm0
    mulsd   LC_TWO(%rip), %xmm0
    movsd   S1(%rsp), %xmm1
    mulsd   LC_SEVEN(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   S2(%rsp), %xmm1
    mulsd   LC_ELEVEN(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   LC_SIX(%rip), %xmm0
    movsd   %xmm0, R1(%rsp)

    /* R2 = (-s1 + 5*s2 + 2*s3)/6. */
    xorpd   %xmm0, %xmm0
    subsd   S1(%rsp), %xmm0
    movsd   S2(%rsp), %xmm1
    mulsd   LC_FIVE(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   S3(%rsp), %xmm1
    mulsd   LC_TWO(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   LC_SIX(%rip), %xmm0
    movsd   %xmm0, R2(%rsp)

    /* R3 = (2*s2 + 5*s3 - s4)/6. */
    movsd   S2(%rsp), %xmm0
    mulsd   LC_TWO(%rip), %xmm0
    movsd   S3(%rsp), %xmm1
    mulsd   LC_FIVE(%rip), %xmm1
    addsd   %xmm1, %xmm0
    subsd   S4(%rsp), %xmm0
    divsd   LC_SIX(%rip), %xmm0
    movsd   %xmm0, R3(%rsp)

    /* L1 = (-s0 + 5*s1 + 2*s2)/6. */
    xorpd   %xmm0, %xmm0
    subsd   S0(%rsp), %xmm0
    movsd   S1(%rsp), %xmm1
    mulsd   LC_FIVE(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   S2(%rsp), %xmm1
    mulsd   LC_TWO(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   LC_SIX(%rip), %xmm0
    movsd   %xmm0, L1(%rsp)

    /* L2 = (2*s1 + 5*s2 - s3)/6. */
    movsd   S1(%rsp), %xmm0
    mulsd   LC_TWO(%rip), %xmm0
    movsd   S2(%rsp), %xmm1
    mulsd   LC_FIVE(%rip), %xmm1
    addsd   %xmm1, %xmm0
    subsd   S3(%rsp), %xmm0
    divsd   LC_SIX(%rip), %xmm0
    movsd   %xmm0, L2(%rsp)

    /* L3 = (11*s2 - 7*s3 + 2*s4)/6. */
    movsd   S2(%rsp), %xmm0
    mulsd   LC_ELEVEN(%rip), %xmm0
    movsd   S3(%rsp), %xmm1
    mulsd   LC_SEVEN(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   S4(%rsp), %xmm1
    mulsd   LC_TWO(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   LC_SIX(%rip), %xmm0
    movsd   %xmm0, L3(%rsp)

    /* b1. */
    movsd   S1(%rsp), %xmm1
    mulsd   LC_TWO(%rip), %xmm1
    movsd   S0(%rsp), %xmm0
    subsd   %xmm1, %xmm0
    addsd   S2(%rsp), %xmm0
    movapd  %xmm0, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   S1(%rsp), %xmm2
    mulsd   LC_FOUR(%rip), %xmm2
    movsd   S0(%rsp), %xmm3
    subsd   %xmm2, %xmm3
    movsd   S2(%rsp), %xmm2
    mulsd   LC_THREE(%rip), %xmm2
    addsd   %xmm2, %xmm3
    movapd  %xmm3, %xmm2
    mulsd   %xmm3, %xmm2

    mulsd   LC_13_12(%rip), %xmm1
    mulsd   LC_QUARTER(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, B1(%rsp)

    /* b2. */
    movsd   S2(%rsp), %xmm1
    mulsd   LC_TWO(%rip), %xmm1
    movsd   S1(%rsp), %xmm0
    subsd   %xmm1, %xmm0
    addsd   S3(%rsp), %xmm0
    movapd  %xmm0, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   S1(%rsp), %xmm2
    subsd   S3(%rsp), %xmm2
    movapd  %xmm2, %xmm3
    mulsd   %xmm2, %xmm3

    mulsd   LC_13_12(%rip), %xmm1
    mulsd   LC_QUARTER(%rip), %xmm3
    addsd   %xmm3, %xmm1
    movsd   %xmm1, B2(%rsp)

    /* b3. */
    movsd   S3(%rsp), %xmm1
    mulsd   LC_TWO(%rip), %xmm1
    movsd   S2(%rsp), %xmm0
    subsd   %xmm1, %xmm0
    addsd   S4(%rsp), %xmm0
    movapd  %xmm0, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   S2(%rsp), %xmm2
    mulsd   LC_THREE(%rip), %xmm2
    movsd   S3(%rsp), %xmm3
    mulsd   LC_FOUR(%rip), %xmm3
    subsd   %xmm3, %xmm2
    addsd   S4(%rsp), %xmm2
    movapd  %xmm2, %xmm3
    mulsd   %xmm2, %xmm3

    mulsd   LC_13_12(%rip), %xmm1
    mulsd   LC_QUARTER(%rip), %xmm3
    addsd   %xmm3, %xmm1
    movsd   %xmm1, B3(%rsp)

    movsd   B1(%rsp), %xmm0
    subsd   B3(%rsp), %xmm0
    andpd   LC_ABS(%rip), %xmm0
    movsd   %xmm0, TAU(%rsp)

    /* ck = 1 + tau/(bk + 1e-36). */
    movsd   B1(%rsp), %xmm1
    addsd   LC_E36(%rip), %xmm1
    movsd   TAU(%rsp), %xmm0
    divsd   %xmm1, %xmm0
    addsd   LC_ONE(%rip), %xmm0
    movsd   %xmm0, C1(%rsp)

    movsd   B2(%rsp), %xmm1
    addsd   LC_E36(%rip), %xmm1
    movsd   TAU(%rsp), %xmm0
    divsd   %xmm1, %xmm0
    addsd   LC_ONE(%rip), %xmm0
    movsd   %xmm0, C2(%rsp)

    movsd   B3(%rsp), %xmm1
    addsd   LC_E36(%rip), %xmm1
    movsd   TAU(%rsp), %xmm0
    divsd   %xmm1, %xmm0
    addsd   LC_ONE(%rip), %xmm0
    movsd   %xmm0, C3(%rsp)

    /* Right-biased weights. */
    movsd   C1(%rsp), %xmm0
    mulsd   LC_01(%rip), %xmm0
    movsd   %xmm0, W1(%rsp)
    movsd   C2(%rsp), %xmm0
    mulsd   LC_06(%rip), %xmm0
    movsd   %xmm0, W2(%rsp)
    movsd   C3(%rsp), %xmm0
    mulsd   LC_03(%rip), %xmm0
    movsd   %xmm0, W3(%rsp)

    movsd   W1(%rsp), %xmm0
    addsd   W2(%rsp), %xmm0
    addsd   W3(%rsp), %xmm0
    movsd   %xmm0, WSUM(%rsp)

    movsd   W1(%rsp), %xmm0
    divsd   WSUM(%rsp), %xmm0
    movsd   %xmm0, W1(%rsp)
    movsd   W2(%rsp), %xmm0
    divsd   WSUM(%rsp), %xmm0
    movsd   %xmm0, W2(%rsp)
    movsd   W3(%rsp), %xmm0
    divsd   WSUM(%rsp), %xmm0
    movsd   %xmm0, W3(%rsp)

    movsd   W1(%rsp), %xmm0
    mulsd   R1(%rsp), %xmm0
    movsd   W2(%rsp), %xmm1
    mulsd   R2(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   W3(%rsp), %xmm1
    mulsd   R3(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, RTMP(%rsp)

    /* Left-biased weights. */
    movsd   C1(%rsp), %xmm0
    mulsd   LC_03(%rip), %xmm0
    movsd   %xmm0, W1(%rsp)
    movsd   C2(%rsp), %xmm0
    mulsd   LC_06(%rip), %xmm0
    movsd   %xmm0, W2(%rsp)
    movsd   C3(%rsp), %xmm0
    mulsd   LC_01(%rip), %xmm0
    movsd   %xmm0, W3(%rsp)

    movsd   W1(%rsp), %xmm0
    addsd   W2(%rsp), %xmm0
    addsd   W3(%rsp), %xmm0
    movsd   %xmm0, WSUM(%rsp)

    movsd   W1(%rsp), %xmm0
    divsd   WSUM(%rsp), %xmm0
    movsd   %xmm0, W1(%rsp)
    movsd   W2(%rsp), %xmm0
    divsd   WSUM(%rsp), %xmm0
    movsd   %xmm0, W2(%rsp)
    movsd   W3(%rsp), %xmm0
    divsd   WSUM(%rsp), %xmm0
    movsd   %xmm0, W3(%rsp)

    movsd   W1(%rsp), %xmm0
    mulsd   L1(%rsp), %xmm0
    movsd   W2(%rsp), %xmm1
    mulsd   L2(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   W3(%rsp), %xmm1
    mulsd   L3(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, LTMP(%rsp)

    /* Apply flattening. */
    movsd   LC_ONE(%rip), %xmm6
    subsd   FLAT(%rsp), %xmm6

    movsd   FLAT(%rsp), %xmm0
    mulsd   LTMP(%rsp), %xmm0
    movapd  %xmm6, %xmm1
    mulsd   S2(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, LTMP(%rsp)

    movsd   FLAT(%rsp), %xmm0
    mulsd   RTMP(%rsp), %xmm0
    movapd  %xmm6, %xmm1
    mulsd   S2(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, RTMP(%rsp)

    /* Monotonicity limiter. */
    movsd   RTMP(%rsp), %xmm0
    subsd   S2(%rsp), %xmm0
    movsd   S2(%rsp), %xmm1
    subsd   LTMP(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lreset_face_values
    jmp     .Lstore_face_values

.Lreset_face_values:
    movsd   S2(%rsp), %xmm0
    movsd   %xmm0, LTMP(%rsp)
    movsd   %xmm0, RTMP(%rsp)

.Lstore_face_values:
    movsd   LTMP(%rsp), %xmm0
    movsd   %xmm0, CUR_L(%rsp,%r11,1)
    movsd   RTMP(%rsp), %xmm0
    movsd   %xmm0, CUR_R(%rsp,%r11,1)

    addq    $8, %r11
    cmpq    $56, %r11
    jb      .Lvariable_loop

    /* Density and pressure floors. */
    movsd   CUR_L+0(%rsp), %xmm0
    maxsd   SMALLDENS(%rsp), %xmm0
    movsd   %xmm0, CUR_L+0(%rsp)
    movsd   CUR_R+0(%rsp), %xmm0
    maxsd   SMALLDENS(%rsp), %xmm0
    movsd   %xmm0, CUR_R+0(%rsp)

    movsd   CUR_L+32(%rsp), %xmm0
    maxsd   SMALLPRES(%rsp), %xmm0
    movsd   %xmm0, CUR_L+32(%rsp)
    movsd   CUR_R+32(%rsp), %xmm0
    maxsd   SMALLPRES(%rsp), %xmm0
    movsd   %xmm0, CUR_R+32(%rsp)

    cmpq    $-1, %r15
    je      .Lstate_advance

    /* Riemann problem: L = right[f-1], R = left[f]. */
    leaq    PREV_R(%rsp), %r10
    leaq    CUR_L(%rsp), %r11

    movsd   0(%r10), %xmm0
    minsd   0(%r11), %xmm0
    minsd   32(%r10), %xmm0
    minsd   32(%r11), %xmm0
    movsd   TINY(%rsp), %xmm1
    ucomisd %xmm1, %xmm0
    jb      .Lzero_flux

    /* Sound speeds and signal speeds. */
    movsd   40(%r10), %xmm0
    mulsd   32(%r10), %xmm0
    divsd   0(%r10), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, CL(%rsp)

    movsd   40(%r11), %xmm0
    mulsd   32(%r11), %xmm0
    divsd   0(%r11), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, CR(%rsp)

    movsd   8(%r10), %xmm0
    subsd   CL(%rsp), %xmm0
    movsd   8(%r11), %xmm1
    subsd   CR(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, SL(%rsp)

    movsd   8(%r10), %xmm0
    addsd   CL(%rsp), %xmm0
    movsd   8(%r11), %xmm1
    addsd   CR(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, SR(%rsp)

    MAKE_UF %r10, UL, FLUX_L
    MAKE_UF %r11, UR, FLUX_R

    cmpq    $0, HYBRID(%rsp)
    je      .Lstandard_riemann
    movq    (%r12,%r15,8), %rax
    orq     8(%r12,%r15,8), %rax
    testq   %rax, %rax
    je      .Lstandard_riemann

    /* Hybrid,HLL at marked shocks. */
    xorpd   %xmm1, %xmm1
    movsd   SL(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    ja      .Luse_flux_l
    movsd   SR(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .Luse_flux_r
    jmp     .Lhll_flux

.Lstandard_riemann:
    xorpd   %xmm1, %xmm1
    movsd   SL(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .Luse_flux_l
    movsd   SR(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .Luse_flux_r
    jmp     .Lhllc_flux

.Luse_flux_l:
    leaq    FLUX_L(%rsp), %rax
    jmp     .Lcopy_riemann_flux

.Luse_flux_r:
    leaq    FLUX_R(%rsp), %rax

.Lcopy_riemann_flux:
    movups  0(%rax), %xmm0
    movups  %xmm0, FOUT+0(%rsp)
    movups  16(%rax), %xmm0
    movups  %xmm0, FOUT+16(%rsp)
    movsd   32(%rax), %xmm0
    movsd   %xmm0, FOUT+32(%rsp)
    jmp     .Lviscosity

.Lhll_flux:
    movsd   SR(%rsp), %xmm0
    subsd   SL(%rsp), %xmm0
    movsd   %xmm0, DENOM(%rsp)
    xorl    %eax, %eax

.Lhll_loop:
    movsd   SR(%rsp), %xmm0
    mulsd   FLUX_L(%rsp,%rax,1), %xmm0
    movsd   SL(%rsp), %xmm1
    mulsd   FLUX_R(%rsp,%rax,1), %xmm1
    subsd   %xmm1, %xmm0

    movsd   SR(%rsp), %xmm1
    mulsd   SL(%rsp), %xmm1
    movsd   UR(%rsp,%rax,1), %xmm2
    subsd   UL(%rsp,%rax,1), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    divsd   DENOM(%rsp), %xmm0
    movsd   %xmm0, FOUT(%rsp,%rax,1)

    addq    $8, %rax
    cmpq    $40, %rax
    jb      .Lhll_loop
    jmp     .Lviscosity

.Lhllc_flux:
    movsd   PREV_R+0(%rsp), %xmm0
    movsd   SL(%rsp), %xmm1
    subsd   PREV_R+8(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, LM(%rsp)

    movsd   CUR_L+0(%rsp), %xmm0
    movsd   SR(%rsp), %xmm1
    subsd   CUR_L+8(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, RM(%rsp)

    movsd   RM(%rsp), %xmm0
    mulsd   CUR_L+8(%rsp), %xmm0
    movsd   LM(%rsp), %xmm1
    mulsd   PREV_R+8(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    addsd   PREV_R+32(%rsp), %xmm0
    subsd   CUR_L+32(%rsp), %xmm0
    movsd   RM(%rsp), %xmm1
    subsd   LM(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, QS(%rsp)

    movsd   QS(%rsp), %xmm0
    subsd   PREV_R+8(%rsp), %xmm0
    mulsd   LM(%rsp), %xmm0
    addsd   PREV_R+32(%rsp), %xmm0
    movsd   %xmm0, PS(%rsp)

    xorpd   %xmm1, %xmm1
    movsd   QS(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .Lhllc_choose_left

    leaq    CUR_L(%rsp), %r8
    leaq    UR(%rsp), %r9
    leaq    FLUX_R(%rsp), %r10
    movsd   SR(%rsp), %xmm0
    movsd   %xmm0, SS(%rsp)
    jmp     .Lhllc_common

.Lhllc_choose_left:
    leaq    PREV_R(%rsp), %r8
    leaq    UL(%rsp), %r9
    leaq    FLUX_L(%rsp), %r10
    movsd   SL(%rsp), %xmm0
    movsd   %xmm0, SS(%rsp)

.Lhllc_common:
    movsd   SS(%rsp), %xmm0
    subsd   8(%r8), %xmm0
    movsd   %xmm0, NK(%rsp)
    movsd   SS(%rsp), %xmm0
    subsd   QS(%rsp), %xmm0
    movsd   %xmm0, DK(%rsp)

    movsd   0(%r8), %xmm0
    mulsd   NK(%rsp), %xmm0
    divsd   DK(%rsp), %xmm0
    movsd   %xmm0, US+0(%rsp)
    mulsd   QS(%rsp), %xmm0
    movsd   %xmm0, US+8(%rsp)

    movsd   16(%r9), %xmm0
    mulsd   NK(%rsp), %xmm0
    divsd   DK(%rsp), %xmm0
    movsd   %xmm0, US+16(%rsp)

    movsd   24(%r9), %xmm0
    mulsd   NK(%rsp), %xmm0
    divsd   DK(%rsp), %xmm0
    movsd   %xmm0, US+24(%rsp)

    movsd   32(%r9), %xmm0
    mulsd   NK(%rsp), %xmm0
    movsd   PS(%rsp), %xmm1
    mulsd   QS(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%r8), %xmm1
    mulsd   8(%r8), %xmm1
    subsd   %xmm1, %xmm0
    divsd   DK(%rsp), %xmm0
    movsd   %xmm0, US+32(%rsp)

    xorl    %eax, %eax
.Lhllc_combine:
    movsd   US(%rsp,%rax,1), %xmm0
    subsd   (%r9,%rax,1), %xmm0
    mulsd   SS(%rsp), %xmm0
    addsd   (%r10,%rax,1), %xmm0
    movsd   %xmm0, FOUT(%rsp,%rax,1)
    addq    $8, %rax
    cmpq    $40, %rax
    jb      .Lhllc_combine
    jmp     .Lviscosity

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movups  %xmm0, FOUT+0(%rsp)
    movups  %xmm0, FOUT+16(%rsp)
    movsd   %xmm0, FOUT+32(%rsp)

.Lviscosity:
    movsd   CVISC(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .Lstore_flux

    movq    QSTATE(%rsp), %rax
    leaq    56(%rax), %r8
    leaq    112(%rax), %r9

    movsd   8(%r8), %xmm0
    subsd   8(%r9), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   CVISC(%rsp), %xmm0
    movsd   %xmm0, NU(%rsp)

    MAKE_U  %r8, CA
    MAKE_U  %r9, CB

    xorl    %eax, %eax
.Lviscosity_loop:
    movsd   CA(%rsp,%rax,1), %xmm0
    subsd   CB(%rsp,%rax,1), %xmm0
    mulsd   NU(%rsp), %xmm0
    addsd   FOUT(%rsp,%rax,1), %xmm0
    movsd   %xmm0, FOUT(%rsp,%rax,1)
    addq    $8, %rax
    cmpq    $40, %rax
    jb      .Lviscosity_loop

.Lstore_flux:
    movq    %r15, %rax
    leaq    (%rax,%rax,4), %rax
    leaq    (%r13,%rax,8), %rdx
    movups  FOUT+0(%rsp), %xmm0
    movups  %xmm0, 0(%rdx)
    movups  FOUT+16(%rsp), %xmm0
    movups  %xmm0, 16(%rdx)
    movsd   FOUT+32(%rsp), %xmm0
    movsd   %xmm0, 32(%rdx)

.Lstate_advance:
    movups  CUR_R+0(%rsp), %xmm0
    movups  %xmm0, PREV_R+0(%rsp)
    movups  CUR_R+16(%rsp), %xmm0
    movups  %xmm0, PREV_R+16(%rsp)
    movups  CUR_R+32(%rsp), %xmm0
    movups  %xmm0, PREV_R+32(%rsp)
    movsd   CUR_R+48(%rsp), %xmm0
    movsd   %xmm0, PREV_R+48(%rsp)

    incq    %r15
    movq    QSTATE(%rsp), %rax
    addq    $56, %rax
    movq    %rax, QSTATE(%rsp)

    cmpq    %r14, %r15
    jle     .Lstate_loop

    addq    $LOCAL_SIZE, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .p2align 4
LC_ABS:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
LC_ONE:
    .double 1.0
LC_TWO:
    .double 2.0
LC_THREE:
    .double 3.0
LC_FOUR:
    .double 4.0
LC_FIVE:
    .double 5.0
LC_SIX:
    .double 6.0
LC_SEVEN:
    .double 7.0
LC_ELEVEN:
    .double 11.0
LC_HALF:
    .double 0.5
LC_QUARTER:
    .double 0.25
LC_13_12:
    .double 1.0833333333333333333333333333333333
LC_01:
    .double 0.1
LC_03:
    .double 0.3
LC_06:
    .double 0.6
LC_085:
    .double 0.85
LC_075:
    .double 0.75
LC_010:
    .double 0.10
LC_050:
    .double 0.50
LC_E99:
    .double 1e-99
LC_E36:
    .double 1e-36

    .section .note.GNU-stack,"",@progbits
