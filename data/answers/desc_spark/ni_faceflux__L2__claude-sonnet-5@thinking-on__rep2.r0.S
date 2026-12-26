/* ni_faceflux: x86-64 SysV, AT&T syntax, SSE2/AVX-capable CPU (SSE2 only used) */

.section .rodata
.align 16
abs_mask:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.align 8
c_one:      .double 1.0
c_zero:     .double 0.0
c_two:      .double 2.0
c_three:    .double 3.0
c_four:     .double 4.0
c_half:     .double 0.5
c_quarter:  .double 0.25
c_1_3:      .double 0.3333333333333333
c_7_6:      .double 1.1666666666666667
c_11_6:     .double 1.8333333333333333
c_1_6:      .double 0.16666666666666666
c_5_6:      .double 0.8333333333333334
c_13_12:    .double 1.0833333333333333
c_eta:      .double 1e-99
c_betatiny: .double 1e-36
c_085:      .double 0.85
c_075:      .double 0.75
c_010:      .double 0.10
c_050:      .double 0.50
gP1:        .double 0.1
gP2:        .double 0.6
gP3:        .double 0.3
gM1:        .double 0.3
gM2:        .double 0.6
gM3:        .double 0.1

/* ---- stack frame offsets ---- */
.equ TINY_OFF,       0
.equ SMALLDENS_OFF,  8
.equ SMALLPRES_OFF, 16
.equ CVISC_OFF,     24
.equ PREVQP_OFF,    32
.equ CURQP_OFF,     88
.equ CURQM_OFF,    144
.equ FC_OFF,       200
.equ TA_OFF,       208
.equ P1_OFF,       216
.equ P2_OFF,       224
.equ P3_OFF,       232
.equ M1_OFF,       240
.equ M2_OFF,       248
.equ M3_OFF,       256
.equ BETA1_OFF,    264
.equ BETA2_OFF,    272
.equ BETA3_OFF,    280
.equ TAU5_OFF,     288
.equ RATIO1_OFF,   296
.equ RATIO2_OFF,   304
.equ RATIO3_OFF,   312
.equ ALPHAP1_OFF,  320
.equ ALPHAP2_OFF,  328
.equ ALPHAP3_OFF,  336
.equ SUMP_OFF,     344
.equ ALPHAM1_OFF,  352
.equ ALPHAM2_OFF,  360
.equ ALPHAM3_OFF,  368
.equ SUMM_OFF,     376
.equ QPPRE_OFF,    384
.equ QMPRE_OFF,    392
.equ QP_OFF,       400
.equ QM_OFF,       408
.equ H_OFF,        416
.equ VL_OFF,       424
.equ VR_OFF,       480
.equ CL_OFF,       536
.equ CR_OFF,       544
.equ SL_OFF,       552
.equ SR_OFF,       560
.equ EL_OFF,       568
.equ ER_OFF,       576
.equ QSTAR_OFF,    584
.equ PSTAR_OFF,    592
.equ NL_OFF,       600
.equ NR_OFF,       608
.equ DL_OFF,       616
.equ DR_OFF,       624
.equ T_RMSR_OFF,   632
.equ T_LMSL_OFF,   640
.equ T_NUM_OFF,    648
.equ T_DEN_OFF,    656
.equ T_NU_OFF,     664
.equ UL_OFF,       672
.equ UR_OFF,       712
.equ FL_OFF,       752
.equ FR_OFF,       792
.equ USL_OFF,      832
.equ USR_OFF,      872
.equ FRES_OFF,     912
.equ WA_OFF,       952
.equ WB_OFF,       992
.equ FRAME_SIZE,  1040

.text
.globl ni_faceflux
.type ni_faceflux,@function
ni_faceflux:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $FRAME_SIZE, %rsp

    movq  %rdi, %rbx      /* n */
    movq  %rsi, %r12      /* q */
    movq  %rdx, %r13      /* shock */
    movq  %rcx, %r14      /* hybrid */
    movq  %r8,  %r15      /* flux */

    movsd %xmm0, TINY_OFF(%rsp)
    movsd %xmm1, SMALLDENS_OFF(%rsp)
    movsd %xmm2, SMALLPRES_OFF(%rsp)
    movsd %xmm3, CVISC_OFF(%rsp)

    movq  $-1, %r10

loop_start:
    cmpq  %rbx, %r10
    jg    loop_end

    movq  %r10, %rax
    addq  $3, %rax
    imulq $56, %rax
    addq  %r12, %rax
    movq  %rax, %r9

    /* ---------------- flattening ---------------- */
    movsd -80(%r9), %xmm0
    movsd -24(%r9), %xmm1
    movsd  32(%r9), %xmm2
    movsd  88(%r9), %xmm3
    movsd 144(%r9), %xmm4
    movsd  40(%r9), %xmm5
    movsd   8(%r9), %xmm6
    movsd  64(%r9), %xmm7

    movsd %xmm3, %xmm8
    subsd %xmm1, %xmm8
    andpd abs_mask(%rip), %xmm8

    movsd %xmm4, %xmm9
    subsd %xmm0, %xmm9
    andpd abs_mask(%rip), %xmm9

    movsd c_eta(%rip), %xmm10
    maxsd %xmm9, %xmm10

    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11

    movsd %xmm5, %xmm12
    mulsd %xmm2, %xmm12

    movsd %xmm8, %xmm13
    divsd %xmm12, %xmm13

    movsd c_085(%rip), %xmm14
    subsd %xmm11, %xmm14
    movsd c_010(%rip), %xmm15
    divsd %xmm15, %xmm14
    movsd c_one(%rip), %xmm15
    minsd %xmm15, %xmm14
    movsd c_zero(%rip), %xmm15
    maxsd %xmm15, %xmm14
    movsd %xmm14, TA_OFF(%rsp)

    comisd %xmm6, %xmm7
    jb flat_true
    movsd c_one(%rip), %xmm14
    jmp flat_done
flat_true:
    movsd c_075(%rip), %xmm1
    subsd %xmm13, %xmm1
    movsd c_050(%rip), %xmm2
    divsd %xmm2, %xmm1
    movsd c_one(%rip), %xmm2
    minsd %xmm2, %xmm1
    movsd TA_OFF(%rsp), %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, %xmm14
flat_done:
    movsd %xmm14, FC_OFF(%rsp)

    /* ---------------- WENO over 7 variables ---------------- */
    movq %r9, %r8
    xor  %ecx, %ecx
v_loop:
    movsd -112(%r8), %xmm0
    movsd  -56(%r8), %xmm1
    movsd    (%r8), %xmm2
    movsd   56(%r8), %xmm3
    movsd  112(%r8), %xmm4

    movsd c_1_3(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd c_7_6(%rip), %xmm6
    mulsd %xmm1, %xmm6
    movsd c_11_6(%rip), %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm5, %xmm8
    subsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    movsd %xmm8, P1_OFF(%rsp)

    movsd c_1_6(%rip), %xmm5
    mulsd %xmm1, %xmm5
    movsd c_5_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    movsd c_1_3(%rip), %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    subsd %xmm5, %xmm8
    movsd %xmm8, P2_OFF(%rsp)

    movsd c_1_3(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd c_5_6(%rip), %xmm6
    mulsd %xmm3, %xmm6
    movsd c_1_6(%rip), %xmm7
    mulsd %xmm4, %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    subsd %xmm7, %xmm8
    movsd %xmm8, P3_OFF(%rsp)

    movsd c_1_6(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd c_5_6(%rip), %xmm6
    mulsd %xmm1, %xmm6
    movsd c_1_3(%rip), %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    subsd %xmm5, %xmm8
    movsd %xmm8, M1_OFF(%rsp)

    movsd c_1_3(%rip), %xmm5
    mulsd %xmm1, %xmm5
    movsd c_5_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    movsd c_1_6(%rip), %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    subsd %xmm7, %xmm8
    movsd %xmm8, M2_OFF(%rsp)

    movsd c_11_6(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd c_7_6(%rip), %xmm6
    mulsd %xmm3, %xmm6
    movsd c_1_3(%rip), %xmm7
    mulsd %xmm4, %xmm7
    movsd %xmm5, %xmm8
    subsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    movsd %xmm8, M3_OFF(%rsp)

    movsd %xmm1, %xmm6
    mulsd c_two(%rip), %xmm6
    movsd %xmm0, %xmm5
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    movsd c_13_12(%rip), %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm1, %xmm6
    mulsd c_four(%rip), %xmm6
    movsd %xmm0, %xmm8
    subsd %xmm6, %xmm8
    movsd %xmm2, %xmm9
    mulsd c_three(%rip), %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm8, %xmm8
    movsd c_quarter(%rip), %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, BETA1_OFF(%rsp)

    movsd %xmm2, %xmm6
    mulsd c_two(%rip), %xmm6
    movsd %xmm1, %xmm5
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    movsd c_13_12(%rip), %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm1, %xmm8
    subsd %xmm3, %xmm8
    mulsd %xmm8, %xmm8
    movsd c_quarter(%rip), %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, BETA2_OFF(%rsp)

    movsd %xmm3, %xmm6
    mulsd c_two(%rip), %xmm6
    movsd %xmm2, %xmm5
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    movsd c_13_12(%rip), %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm2, %xmm8
    mulsd c_three(%rip), %xmm8
    movsd %xmm3, %xmm9
    mulsd c_four(%rip), %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    movsd c_quarter(%rip), %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, BETA3_OFF(%rsp)

    movsd BETA1_OFF(%rsp), %xmm5
    movsd BETA3_OFF(%rsp), %xmm6
    subsd %xmm6, %xmm5
    andpd abs_mask(%rip), %xmm5
    movsd %xmm5, TAU5_OFF(%rsp)

    movsd BETA1_OFF(%rsp), %xmm0
    addsd c_betatiny(%rip), %xmm0
    movsd TAU5_OFF(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd c_one(%rip), %xmm1
    movsd %xmm1, RATIO1_OFF(%rsp)

    movsd BETA2_OFF(%rsp), %xmm0
    addsd c_betatiny(%rip), %xmm0
    movsd TAU5_OFF(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd c_one(%rip), %xmm1
    movsd %xmm1, RATIO2_OFF(%rsp)

    movsd BETA3_OFF(%rsp), %xmm0
    addsd c_betatiny(%rip), %xmm0
    movsd TAU5_OFF(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd c_one(%rip), %xmm1
    movsd %xmm1, RATIO3_OFF(%rsp)

    movsd RATIO1_OFF(%rsp), %xmm0
    mulsd gP1(%rip), %xmm0
    movsd %xmm0, ALPHAP1_OFF(%rsp)
    movsd RATIO2_OFF(%rsp), %xmm0
    mulsd gP2(%rip), %xmm0
    movsd %xmm0, ALPHAP2_OFF(%rsp)
    movsd RATIO3_OFF(%rsp), %xmm0
    mulsd gP3(%rip), %xmm0
    movsd %xmm0, ALPHAP3_OFF(%rsp)
    movsd ALPHAP1_OFF(%rsp), %xmm0
    addsd ALPHAP2_OFF(%rsp), %xmm0
    addsd ALPHAP3_OFF(%rsp), %xmm0
    movsd %xmm0, SUMP_OFF(%rsp)

    movsd RATIO1_OFF(%rsp), %xmm0
    mulsd gM1(%rip), %xmm0
    movsd %xmm0, ALPHAM1_OFF(%rsp)
    movsd RATIO2_OFF(%rsp), %xmm0
    mulsd gM2(%rip), %xmm0
    movsd %xmm0, ALPHAM2_OFF(%rsp)
    movsd RATIO3_OFF(%rsp), %xmm0
    mulsd gM3(%rip), %xmm0
    movsd %xmm0, ALPHAM3_OFF(%rsp)
    movsd ALPHAM1_OFF(%rsp), %xmm0
    addsd ALPHAM2_OFF(%rsp), %xmm0
    addsd ALPHAM3_OFF(%rsp), %xmm0
    movsd %xmm0, SUMM_OFF(%rsp)

    movsd ALPHAP1_OFF(%rsp), %xmm0
    mulsd P1_OFF(%rsp), %xmm0
    movsd ALPHAP2_OFF(%rsp), %xmm1
    mulsd P2_OFF(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd ALPHAP3_OFF(%rsp), %xmm1
    mulsd P3_OFF(%rsp), %xmm1
    addsd %xmm1, %xmm0
    divsd SUMP_OFF(%rsp), %xmm0
    movsd %xmm0, QPPRE_OFF(%rsp)

    movsd ALPHAM1_OFF(%rsp), %xmm0
    mulsd M1_OFF(%rsp), %xmm0
    movsd ALPHAM2_OFF(%rsp), %xmm1
    mulsd M2_OFF(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd ALPHAM3_OFF(%rsp), %xmm1
    mulsd M3_OFF(%rsp), %xmm1
    addsd %xmm1, %xmm0
    divsd SUMM_OFF(%rsp), %xmm0
    movsd %xmm0, QMPRE_OFF(%rsp)

    movsd FC_OFF(%rsp), %xmm0
    movsd QPPRE_OFF(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd c_one(%rip), %xmm2
    subsd %xmm0, %xmm2
    movsd (%r8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, QP_OFF(%rsp)

    movsd FC_OFF(%rsp), %xmm0
    movsd QMPRE_OFF(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd c_one(%rip), %xmm2
    subsd %xmm0, %xmm2
    movsd (%r8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, QM_OFF(%rsp)

    movsd QP_OFF(%rsp), %xmm0
    movsd (%r8), %xmm1
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    movsd QM_OFF(%rsp), %xmm3
    movsd %xmm1, %xmm4
    subsd %xmm3, %xmm4
    mulsd %xmm4, %xmm2
    xorpd %xmm5, %xmm5
    comisd %xmm2, %xmm5
    jae do_reset
    jmp qpm_merge
do_reset:
    movsd %xmm1, QP_OFF(%rsp)
    movsd %xmm1, QM_OFF(%rsp)
qpm_merge:
    movsd QP_OFF(%rsp), %xmm0
    movsd %xmm0, CURQP_OFF(%rsp,%rcx,8)
    movsd QM_OFF(%rsp), %xmm0
    movsd %xmm0, CURQM_OFF(%rsp,%rcx,8)

    addq $8, %r8
    incq %rcx
    cmpq $7, %rcx
    jl v_loop

    /* ---------------- face flux (only when C>=0) ---------------- */
    cmpq $0, %r10
    jl skip_face

    movsd (PREVQP_OFF+0)(%rsp), %xmm0
    movsd SMALLDENS_OFF(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (VL_OFF+0)(%rsp)
    movsd (PREVQP_OFF+8)(%rsp), %xmm0
    movsd %xmm0, (VL_OFF+8)(%rsp)
    movsd (PREVQP_OFF+16)(%rsp), %xmm0
    movsd %xmm0, (VL_OFF+16)(%rsp)
    movsd (PREVQP_OFF+24)(%rsp), %xmm0
    movsd %xmm0, (VL_OFF+24)(%rsp)
    movsd (PREVQP_OFF+32)(%rsp), %xmm0
    movsd SMALLPRES_OFF(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (VL_OFF+32)(%rsp)
    movsd (PREVQP_OFF+40)(%rsp), %xmm0
    movsd %xmm0, (VL_OFF+40)(%rsp)
    movsd (PREVQP_OFF+48)(%rsp), %xmm0
    movsd %xmm0, (VL_OFF+48)(%rsp)

    movsd (CURQM_OFF+0)(%rsp), %xmm0
    movsd SMALLDENS_OFF(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (VR_OFF+0)(%rsp)
    movsd (CURQM_OFF+8)(%rsp), %xmm0
    movsd %xmm0, (VR_OFF+8)(%rsp)
    movsd (CURQM_OFF+16)(%rsp), %xmm0
    movsd %xmm0, (VR_OFF+16)(%rsp)
    movsd (CURQM_OFF+24)(%rsp), %xmm0
    movsd %xmm0, (VR_OFF+24)(%rsp)
    movsd (CURQM_OFF+32)(%rsp), %xmm0
    movsd SMALLPRES_OFF(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (VR_OFF+32)(%rsp)
    movsd (CURQM_OFF+40)(%rsp), %xmm0
    movsd %xmm0, (VR_OFF+40)(%rsp)
    movsd (CURQM_OFF+48)(%rsp), %xmm0
    movsd %xmm0, (VR_OFF+48)(%rsp)

    leaq (%r13,%r10,8), %rax
    movq (%rax), %rcx
    movq 8(%rax), %rdx
    movq %rcx, %rsi
    orq  %rdx, %rsi
    movq %rsi, H_OFF(%rsp)

    movsd (VL_OFF+0)(%rsp), %xmm0
    comisd TINY_OFF(%rsp), %xmm0
    jb do_zero_flux
    movsd (VL_OFF+32)(%rsp), %xmm0
    comisd TINY_OFF(%rsp), %xmm0
    jb do_zero_flux
    movsd (VR_OFF+0)(%rsp), %xmm0
    comisd TINY_OFF(%rsp), %xmm0
    jb do_zero_flux
    movsd (VR_OFF+32)(%rsp), %xmm0
    comisd TINY_OFF(%rsp), %xmm0
    jb do_zero_flux
    jmp do_riemann_full

do_zero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (FRES_OFF+0)(%rsp)
    movsd %xmm0, (FRES_OFF+8)(%rsp)
    movsd %xmm0, (FRES_OFF+16)(%rsp)
    movsd %xmm0, (FRES_OFF+24)(%rsp)
    movsd %xmm0, (FRES_OFF+32)(%rsp)
    jmp do_after_riemann

do_riemann_full:
    movsd (VL_OFF+40)(%rsp), %xmm0
    mulsd (VL_OFF+32)(%rsp), %xmm0
    divsd (VL_OFF+0)(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, CL_OFF(%rsp)

    movsd (VR_OFF+40)(%rsp), %xmm0
    mulsd (VR_OFF+32)(%rsp), %xmm0
    divsd (VR_OFF+0)(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, CR_OFF(%rsp)

    movsd (VL_OFF+8)(%rsp), %xmm0
    subsd CL_OFF(%rsp), %xmm0
    movsd (VR_OFF+8)(%rsp), %xmm1
    subsd CR_OFF(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, SL_OFF(%rsp)

    movsd (VL_OFF+8)(%rsp), %xmm0
    addsd CL_OFF(%rsp), %xmm0
    movsd (VR_OFF+8)(%rsp), %xmm1
    addsd CR_OFF(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, SR_OFF(%rsp)

    movsd (VL_OFF+8)(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd (VL_OFF+16)(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd (VL_OFF+24)(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd (VL_OFF+0)(%rsp), %xmm0
    mulsd c_half(%rip), %xmm0
    addsd (VL_OFF+48)(%rsp), %xmm0
    movsd %xmm0, EL_OFF(%rsp)

    movsd (VR_OFF+8)(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd (VR_OFF+16)(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd (VR_OFF+24)(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd (VR_OFF+0)(%rsp), %xmm0
    mulsd c_half(%rip), %xmm0
    addsd (VR_OFF+48)(%rsp), %xmm0
    movsd %xmm0, ER_OFF(%rsp)

    movsd (VL_OFF+0)(%rsp), %xmm0
    movsd %xmm0, (UL_OFF+0)(%rsp)
    movsd (VL_OFF+8)(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (UL_OFF+8)(%rsp)
    movsd (VL_OFF+16)(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (UL_OFF+16)(%rsp)
    movsd (VL_OFF+24)(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (UL_OFF+24)(%rsp)
    movsd EL_OFF(%rsp), %xmm1
    movsd %xmm1, (UL_OFF+32)(%rsp)

    movsd (VR_OFF+0)(%rsp), %xmm0
    movsd %xmm0, (UR_OFF+0)(%rsp)
    movsd (VR_OFF+8)(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (UR_OFF+8)(%rsp)
    movsd (VR_OFF+16)(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (UR_OFF+16)(%rsp)
    movsd (VR_OFF+24)(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (UR_OFF+24)(%rsp)
    movsd ER_OFF(%rsp), %xmm1
    movsd %xmm1, (UR_OFF+32)(%rsp)

    movsd (UL_OFF+8)(%rsp), %xmm0
    movsd %xmm0, (FL_OFF+0)(%rsp)
    movsd %xmm0, %xmm1
    mulsd (VL_OFF+8)(%rsp), %xmm1
    addsd (VL_OFF+32)(%rsp), %xmm1
    movsd %xmm1, (FL_OFF+8)(%rsp)
    movsd %xmm0, %xmm1
    mulsd (VL_OFF+16)(%rsp), %xmm1
    movsd %xmm1, (FL_OFF+16)(%rsp)
    movsd %xmm0, %xmm1
    mulsd (VL_OFF+24)(%rsp), %xmm1
    movsd %xmm1, (FL_OFF+24)(%rsp)
    movsd EL_OFF(%rsp), %xmm1
    addsd (VL_OFF+32)(%rsp), %xmm1
    mulsd (VL_OFF+8)(%rsp), %xmm1
    movsd %xmm1, (FL_OFF+32)(%rsp)

    movsd (UR_OFF+8)(%rsp), %xmm0
    movsd %xmm0, (FR_OFF+0)(%rsp)
    movsd %xmm0, %xmm1
    mulsd (VR_OFF+8)(%rsp), %xmm1
    addsd (VR_OFF+32)(%rsp), %xmm1
    movsd %xmm1, (FR_OFF+8)(%rsp)
    movsd %xmm0, %xmm1
    mulsd (VR_OFF+16)(%rsp), %xmm1
    movsd %xmm1, (FR_OFF+16)(%rsp)
    movsd %xmm0, %xmm1
    mulsd (VR_OFF+24)(%rsp), %xmm1
    movsd %xmm1, (FR_OFF+24)(%rsp)
    movsd ER_OFF(%rsp), %xmm1
    addsd (VR_OFF+32)(%rsp), %xmm1
    mulsd (VR_OFF+8)(%rsp), %xmm1
    movsd %xmm1, (FR_OFF+32)(%rsp)

    movsd SR_OFF(%rsp), %xmm0
    subsd (VR_OFF+8)(%rsp), %xmm0
    mulsd (VR_OFF+0)(%rsp), %xmm0
    movsd %xmm0, T_RMSR_OFF(%rsp)

    movsd SL_OFF(%rsp), %xmm0
    subsd (VL_OFF+8)(%rsp), %xmm0
    mulsd (VL_OFF+0)(%rsp), %xmm0
    movsd %xmm0, T_LMSL_OFF(%rsp)

    movsd T_RMSR_OFF(%rsp), %xmm0
    mulsd (VR_OFF+8)(%rsp), %xmm0
    movsd T_LMSL_OFF(%rsp), %xmm1
    mulsd (VL_OFF+8)(%rsp), %xmm1
    subsd %xmm1, %xmm0
    addsd (VL_OFF+32)(%rsp), %xmm0
    subsd (VR_OFF+32)(%rsp), %xmm0
    movsd %xmm0, T_NUM_OFF(%rsp)

    movsd T_RMSR_OFF(%rsp), %xmm0
    subsd T_LMSL_OFF(%rsp), %xmm0
    movsd %xmm0, T_DEN_OFF(%rsp)

    movsd T_NUM_OFF(%rsp), %xmm0
    divsd T_DEN_OFF(%rsp), %xmm0
    movsd %xmm0, QSTAR_OFF(%rsp)

    movsd SL_OFF(%rsp), %xmm0
    subsd (VL_OFF+8)(%rsp), %xmm0
    movsd %xmm0, NL_OFF(%rsp)

    movsd SR_OFF(%rsp), %xmm0
    subsd (VR_OFF+8)(%rsp), %xmm0
    movsd %xmm0, NR_OFF(%rsp)

    movsd SL_OFF(%rsp), %xmm0
    subsd QSTAR_OFF(%rsp), %xmm0
    movsd %xmm0, DL_OFF(%rsp)

    movsd SR_OFF(%rsp), %xmm0
    subsd QSTAR_OFF(%rsp), %xmm0
    movsd %xmm0, DR_OFF(%rsp)

    movsd QSTAR_OFF(%rsp), %xmm0
    subsd (VL_OFF+8)(%rsp), %xmm0
    mulsd NL_OFF(%rsp), %xmm0
    mulsd (VL_OFF+0)(%rsp), %xmm0
    addsd (VL_OFF+32)(%rsp), %xmm0
    movsd %xmm0, PSTAR_OFF(%rsp)

    movsd (VL_OFF+0)(%rsp), %xmm0
    mulsd NL_OFF(%rsp), %xmm0
    divsd DL_OFF(%rsp), %xmm0
    movsd %xmm0, (USL_OFF+0)(%rsp)
    movsd %xmm0, %xmm1
    mulsd QSTAR_OFF(%rsp), %xmm1
    movsd %xmm1, (USL_OFF+8)(%rsp)
    movsd %xmm0, %xmm1
    mulsd (VL_OFF+16)(%rsp), %xmm1
    movsd %xmm1, (USL_OFF+16)(%rsp)
    movsd %xmm0, %xmm1
    mulsd (VL_OFF+24)(%rsp), %xmm1
    movsd %xmm1, (USL_OFF+24)(%rsp)
    movsd EL_OFF(%rsp), %xmm1
    mulsd NL_OFF(%rsp), %xmm1
    movsd PSTAR_OFF(%rsp), %xmm2
    mulsd QSTAR_OFF(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd (VL_OFF+32)(%rsp), %xmm2
    mulsd (VL_OFF+8)(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd DL_OFF(%rsp), %xmm1
    movsd %xmm1, (USL_OFF+32)(%rsp)

    movsd (VR_OFF+0)(%rsp), %xmm0
    mulsd NR_OFF(%rsp), %xmm0
    divsd DR_OFF(%rsp), %xmm0
    movsd %xmm0, (USR_OFF+0)(%rsp)
    movsd %xmm0, %xmm1
    mulsd QSTAR_OFF(%rsp), %xmm1
    movsd %xmm1, (USR_OFF+8)(%rsp)
    movsd %xmm0, %xmm1
    mulsd (VR_OFF+16)(%rsp), %xmm1
    movsd %xmm1, (USR_OFF+16)(%rsp)
    movsd %xmm0, %xmm1
    mulsd (VR_OFF+24)(%rsp), %xmm1
    movsd %xmm1, (USR_OFF+24)(%rsp)
    movsd ER_OFF(%rsp), %xmm1
    mulsd NR_OFF(%rsp), %xmm1
    movsd PSTAR_OFF(%rsp), %xmm2
    mulsd QSTAR_OFF(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd (VR_OFF+32)(%rsp), %xmm2
    mulsd (VR_OFF+8)(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd DR_OFF(%rsp), %xmm1
    movsd %xmm1, (USR_OFF+32)(%rsp)

    cmpq $0, %r14
    je do_normal_branch
    cmpq $0, H_OFF(%rsp)
    je do_normal_branch
    jmp do_hybrid_branch

do_normal_branch:
    movsd SL_OFF(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae nb_FL
    movsd QSTAR_OFF(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jae nb_FLstar
    movsd SR_OFF(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jae nb_FRstar
    xor %ecx, %ecx
nb_FR_loop:
    movsd FR_OFF(%rsp,%rcx,8), %xmm0
    movsd %xmm0, FRES_OFF(%rsp,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl nb_FR_loop
    jmp do_after_riemann
nb_FL:
    xor %ecx, %ecx
nb_FL_loop:
    movsd FL_OFF(%rsp,%rcx,8), %xmm0
    movsd %xmm0, FRES_OFF(%rsp,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl nb_FL_loop
    jmp do_after_riemann
nb_FLstar:
    xor %ecx, %ecx
nb_FLstar_loop:
    movsd USL_OFF(%rsp,%rcx,8), %xmm0
    subsd UL_OFF(%rsp,%rcx,8), %xmm0
    mulsd SL_OFF(%rsp), %xmm0
    addsd FL_OFF(%rsp,%rcx,8), %xmm0
    movsd %xmm0, FRES_OFF(%rsp,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl nb_FLstar_loop
    jmp do_after_riemann
nb_FRstar:
    xor %ecx, %ecx
nb_FRstar_loop:
    movsd USR_OFF(%rsp,%rcx,8), %xmm0
    subsd UR_OFF(%rsp,%rcx,8), %xmm0
    mulsd SR_OFF(%rsp), %xmm0
    addsd FR_OFF(%rsp,%rcx,8), %xmm0
    movsd %xmm0, FRES_OFF(%rsp,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl nb_FRstar_loop
    jmp do_after_riemann

do_hybrid_branch:
    movsd SL_OFF(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja hb_FL
    movsd SR_OFF(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb hb_FR
    xor %ecx, %ecx
hb_avg_loop:
    movsd FL_OFF(%rsp,%rcx,8), %xmm0
    mulsd SR_OFF(%rsp), %xmm0
    movsd FR_OFF(%rsp,%rcx,8), %xmm1
    mulsd SL_OFF(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd UR_OFF(%rsp,%rcx,8), %xmm1
    subsd UL_OFF(%rsp,%rcx,8), %xmm1
    mulsd SR_OFF(%rsp), %xmm1
    mulsd SL_OFF(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd SR_OFF(%rsp), %xmm1
    subsd SL_OFF(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, FRES_OFF(%rsp,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl hb_avg_loop
    jmp do_after_riemann
hb_FL:
    xor %ecx, %ecx
hb_FL_loop:
    movsd FL_OFF(%rsp,%rcx,8), %xmm0
    movsd %xmm0, FRES_OFF(%rsp,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl hb_FL_loop
    jmp do_after_riemann
hb_FR:
    xor %ecx, %ecx
hb_FR_loop:
    movsd FR_OFF(%rsp,%rcx,8), %xmm0
    movsd %xmm0, FRES_OFF(%rsp,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl hb_FR_loop
    jmp do_after_riemann

do_after_riemann:
    movsd 8(%r9), %xmm0
    movsd -48(%r9), %xmm1
    subsd %xmm0, %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    mulsd CVISC_OFF(%rsp), %xmm1
    movsd %xmm1, T_NU_OFF(%rsp)

    movsd -56(%r9), %xmm0
    movsd %xmm0, (WA_OFF+0)(%rsp)
    movsd -48(%r9), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (WA_OFF+8)(%rsp)
    movsd -40(%r9), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm4, (WA_OFF+16)(%rsp)
    movsd -32(%r9), %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm0, %xmm6
    movsd %xmm6, (WA_OFF+24)(%rsp)
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm3, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm0, %xmm7
    mulsd c_half(%rip), %xmm7
    addsd -8(%r9), %xmm7
    movsd %xmm7, (WA_OFF+32)(%rsp)

    movsd 0(%r9), %xmm0
    movsd %xmm0, (WB_OFF+0)(%rsp)
    movsd 8(%r9), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (WB_OFF+8)(%rsp)
    movsd 16(%r9), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm4, (WB_OFF+16)(%rsp)
    movsd 24(%r9), %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm0, %xmm6
    movsd %xmm6, (WB_OFF+24)(%rsp)
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm3, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm0, %xmm7
    mulsd c_half(%rip), %xmm7
    addsd 48(%r9), %xmm7
    movsd %xmm7, (WB_OFF+32)(%rsp)

    movq %r10, %rax
    imulq $40, %rax
    addq %r15, %rax
    xor %ecx, %ecx
visc_loop:
    movsd WA_OFF(%rsp,%rcx,8), %xmm0
    subsd WB_OFF(%rsp,%rcx,8), %xmm0
    mulsd T_NU_OFF(%rsp), %xmm0
    addsd FRES_OFF(%rsp,%rcx,8), %xmm0
    movsd %xmm0, (%rax,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl visc_loop

skip_face:
    xor %ecx, %ecx
copy_prevqp:
    movsd CURQP_OFF(%rsp,%rcx,8), %xmm0
    movsd %xmm0, PREVQP_OFF(%rsp,%rcx,8)
    incq %rcx
    cmpq $7, %rcx
    jl copy_prevqp

    incq %r10
    jmp loop_start

loop_end:
    addq $FRAME_SIZE, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size ni_faceflux, .-ni_faceflux
