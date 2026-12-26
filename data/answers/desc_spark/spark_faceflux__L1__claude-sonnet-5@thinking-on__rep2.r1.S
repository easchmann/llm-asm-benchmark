/* spark_faceflux: WENO5 reconstruction + HLL/HLLC Riemann solver + artificial viscosity
 * GNU as, AT&T syntax, x86-64 SysV ABI.
 */

    .macro SLOT name
    .set LOCOFF, LOCOFF+8
    .set \name, -(40+LOCOFF)
    .endm

    .macro CELLPTR idx, dst
    imul $56, \idx, \dst
    add QBASE_SLOT(%rbp), \dst
    .endm

    .macro COPY5 s0,s1,s2,s3,s4,d0,d1,d2,d3,d4
    movsd \s0(%rbp), %xmm0
    movsd %xmm0, \d0(%rbp)
    movsd \s1(%rbp), %xmm0
    movsd %xmm0, \d1(%rbp)
    movsd \s2(%rbp), %xmm0
    movsd %xmm0, \d2(%rbp)
    movsd \s3(%rbp), %xmm0
    movsd %xmm0, \d3(%rbp)
    movsd \s4(%rbp), %xmm0
    movsd %xmm0, \d4(%rbp)
    .endm

    .macro HLLBLEND fl,fr,ul,ur,res
    movsd SR_V(%rbp), %xmm0
    mulsd \fl(%rbp), %xmm0
    movsd SL_V(%rbp), %xmm1
    mulsd \fr(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd SR_V(%rbp), %xmm1
    mulsd SL_V(%rbp), %xmm1
    movsd \ur(%rbp), %xmm2
    subsd \ul(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd SR_V(%rbp), %xmm1
    subsd SL_V(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, \res(%rbp)
    .endm

    .macro HLLCFIN fk,usk,uk,res
    movsd \usk(%rbp), %xmm0
    subsd \uk(%rbp), %xmm0
    mulsd SSTAR(%rbp), %xmm0
    addsd \fk(%rbp), %xmm0
    movsd %xmm0, \res(%rbp)
    .endm

    .macro CALC_USK rho,uu,vv,ww,ee,pp
    movsd \rho(%rbp), %xmm0
    movsd SSTAR(%rbp), %xmm1
    subsd \uu(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    divsd DSTAR(%rbp), %xmm0
    movsd %xmm0, USK0(%rbp)
    movsd %xmm0, %xmm2
    mulsd QS_V(%rbp), %xmm2
    movsd %xmm2, USK1(%rbp)
    movsd %xmm0, %xmm2
    mulsd \vv(%rbp), %xmm2
    movsd %xmm2, USK2(%rbp)
    movsd %xmm0, %xmm2
    mulsd \ww(%rbp), %xmm2
    movsd %xmm2, USK3(%rbp)
    movsd \ee(%rbp), %xmm2
    movsd SSTAR(%rbp), %xmm3
    subsd \uu(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    divsd DSTAR(%rbp), %xmm2
    movsd PS_V(%rbp), %xmm3
    mulsd QS_V(%rbp), %xmm3
    movsd \pp(%rbp), %xmm4
    mulsd \uu(%rbp), %xmm4
    subsd %xmm4, %xmm3
    divsd DSTAR(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, USK4(%rbp)
    .endm

    .set LOCOFF, 0
    SLOT N_SLOT
    SLOT Q_SLOT
    SLOT SHOCK_SLOT
    SLOT HYBRID_SLOT
    SLOT TINY_SLOT
    SLOT SMALLDENS_SLOT
    SLOT SMALLPRES_SLOT
    SLOT CVISC_SLOT
    SLOT FLUX_SLOT
    SLOT QBASE_SLOT
    SLOT CNT_SLOT
    SLOT FLAT_BASE_SLOT
    SLOT LEFT_BASE_SLOT
    SLOT RIGHT_BASE_SLOT
    SLOT RHO_L
    SLOT U_L
    SLOT V_L
    SLOT W_L
    SLOT P_L
    SLOT GAM_L
    SLOT RE_L
    SLOT RHO_R
    SLOT U_R
    SLOT V_R
    SLOT W_R
    SLOT P_R
    SLOT GAM_R
    SLOT RE_R
    SLOT C_L
    SLOT C_R
    SLOT SL_V
    SLOT SR_V
    SLOT E_L
    SLOT E_R
    SLOT UL0
    SLOT UL1
    SLOT UL2
    SLOT UL3
    SLOT UL4
    SLOT UR0
    SLOT UR1
    SLOT UR2
    SLOT UR3
    SLOT UR4
    SLOT FL0
    SLOT FL1
    SLOT FL2
    SLOT FL3
    SLOT FL4
    SLOT FR0
    SLOT FR1
    SLOT FR2
    SLOT FR3
    SLOT FR4
    SLOT QS_V
    SLOT PS_V
    SLOT SSTAR
    SLOT DSTAR
    SLOT USK0
    SLOT USK1
    SLOT USK2
    SLOT USK3
    SLOT USK4
    SLOT RES0
    SLOT RES1
    SLOT RES2
    SLOT RES3
    SLOT RES4
    SLOT NU_V
    SLOT RA
    SLOT UA
    SLOT VA
    SLOT WA
    SLOT REA
    SLOT RB
    SLOT UB
    SLOT VB
    SLOT WB
    SLOT REB
    SLOT CA0
    SLOT CA1
    SLOT CA2
    SLOT CA3
    SLOT CA4
    SLOT CB0
    SLOT CB1
    SLOT CB2
    SLOT CB3
    SLOT CB4

    .section .rodata
    .align 16
absmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
c_zero:    .double 0.0
c_one:     .double 1.0
c_two:     .double 2.0
c_three:   .double 3.0
c_four:    .double 4.0
c_five:    .double 5.0
c_six:     .double 6.0
c_seven:   .double 7.0
c_eleven:  .double 11.0
c_half:    .double 0.5
c_quarter: .double 0.25
c_1312:    .double 1.0833333333333333
c_1em36:   .double 1e-36
c_eps99:   .double 1e-99
c_085:     .double 0.85
c_075:     .double 0.75
c_010:     .double 0.10
c_050:     .double 0.50
c_d_r1:    .double 0.1
c_d_r2:    .double 0.6
c_d_r3:    .double 0.3
c_d_l1:    .double 0.3
c_d_l2:    .double 0.6
c_d_l3:    .double 0.1

    .text
    .globl spark_faceflux
    .type spark_faceflux,@function
spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $LOCOFF, %rsp

    mov %rdi, N_SLOT(%rbp)
    mov %rsi, Q_SLOT(%rbp)
    mov %rdx, SHOCK_SLOT(%rbp)
    mov %rcx, HYBRID_SLOT(%rbp)
    mov %r8, FLUX_SLOT(%rbp)
    movsd %xmm0, TINY_SLOT(%rbp)
    movsd %xmm1, SMALLDENS_SLOT(%rbp)
    movsd %xmm2, SMALLPRES_SLOT(%rbp)
    movsd %xmm3, CVISC_SLOT(%rbp)

    mov Q_SLOT(%rbp), %rax
    add $224, %rax
    mov %rax, QBASE_SLOT(%rbp)

    mov N_SLOT(%rbp), %rax
    add $2, %rax
    mov %rax, CNT_SLOT(%rbp)

    mov %rax, %rcx
    imul $120, %rcx, %rcx
    add $15, %rcx
    and $-16, %rcx
    sub %rcx, %rsp
    mov %rsp, %rbx
    mov %rbx, FLAT_BASE_SLOT(%rbp)

    mov CNT_SLOT(%rbp), %rax
    imul $8, %rax, %rdx
    add %rbx, %rdx
    mov %rdx, LEFT_BASE_SLOT(%rbp)

    mov CNT_SLOT(%rbp), %rax
    imul $56, %rax, %rax
    add %rdx, %rax
    mov %rax, RIGHT_BASE_SLOT(%rbp)

    /* ===================== Phase A: flattening coefficient ===================== */
    mov $-1, %r12
pa_loop:
    mov N_SLOT(%rbp), %rax
    cmp %rax, %r12
    jg pa_done

    lea 1(%r12), %r14

    movsd c_one(%rip), %xmm15

    mov %r12, %r13
    dec %r13
    mov $0, %r9
pa_inner:
    lea -2(%r13), %rax
    CELLPTR %rax, %r8
    movsd 32(%r8), %xmm0

    lea -1(%r13), %rax
    CELLPTR %rax, %r8
    movsd 32(%r8), %xmm1
    movsd 8(%r8), %xmm2

    CELLPTR %r13, %r8
    movsd 32(%r8), %xmm3
    movsd 40(%r8), %xmm4

    lea 1(%r13), %rax
    CELLPTR %rax, %r8
    movsd 32(%r8), %xmm5
    movsd 8(%r8), %xmm6

    lea 2(%r13), %rax
    CELLPTR %rax, %r8
    movsd 32(%r8), %xmm7

    movsd %xmm5, %xmm8
    subsd %xmm1, %xmm8
    andpd absmask(%rip), %xmm8

    movsd %xmm7, %xmm9
    subsd %xmm0, %xmm9
    andpd absmask(%rip), %xmm9

    movsd %xmm9, %xmm10
    maxsd c_eps99(%rip), %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11

    movsd %xmm4, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm8, %xmm13
    divsd %xmm12, %xmm13

    movsd c_085(%rip), %xmm12
    subsd %xmm11, %xmm12
    divsd c_010(%rip), %xmm12
    minsd c_one(%rip), %xmm12
    maxsd c_zero(%rip), %xmm12

    comisd %xmm2, %xmm6
    jb pa_lt
    movsd c_one(%rip), %xmm12
    jmp pa_cont
pa_lt:
    movsd c_075(%rip), %xmm14
    subsd %xmm13, %xmm14
    divsd c_050(%rip), %xmm14
    minsd c_one(%rip), %xmm14
    maxsd c_zero(%rip), %xmm14
    maxsd %xmm14, %xmm12
pa_cont:
    minsd %xmm12, %xmm15

    inc %r13
    inc %r9
    cmp $3, %r9
    jl pa_inner

    mov FLAT_BASE_SLOT(%rbp), %rax
    lea (%rax,%r14,8), %rax
    movsd %xmm15, (%rax)

    inc %r12
    jmp pa_loop
pa_done:

    /* ===================== Phase B: WENO5 face states ===================== */
    mov $-1, %r12
pb_loop:
    mov N_SLOT(%rbp), %rax
    cmp %rax, %r12
    jg pb_done

    lea 1(%r12), %r14

    mov FLAT_BASE_SLOT(%rbp), %rax
    lea (%rax,%r14,8), %rax
    movsd (%rax), %xmm15

    mov $0, %r9
pb_kloop:
    cmp $7, %r9
    jge pb_kdone

    mov %r9, %r10
    imul $8, %r10

    lea -2(%r12), %rax
    CELLPTR %rax, %r8
    movsd (%r8,%r10,1), %xmm0

    lea -1(%r12), %rax
    CELLPTR %rax, %r8
    movsd (%r8,%r10,1), %xmm1

    CELLPTR %r12, %r8
    movsd (%r8,%r10,1), %xmm2

    lea 1(%r12), %rax
    CELLPTR %rax, %r8
    movsd (%r8,%r10,1), %xmm3

    lea 2(%r12), %rax
    CELLPTR %rax, %r8
    movsd (%r8,%r10,1), %xmm4

    /* b1 */
    movsd %xmm0, %xmm8
    movsd %xmm1, %xmm9
    mulsd c_two(%rip), %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm2, %xmm8
    mulsd %xmm8, %xmm8
    mulsd c_1312(%rip), %xmm8
    movsd %xmm8, %xmm5

    movsd %xmm0, %xmm8
    movsd %xmm1, %xmm9
    mulsd c_four(%rip), %xmm9
    subsd %xmm9, %xmm8
    movsd %xmm2, %xmm9
    mulsd c_three(%rip), %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm8, %xmm8
    mulsd c_quarter(%rip), %xmm8
    addsd %xmm8, %xmm5

    /* b2 */
    movsd %xmm1, %xmm8
    movsd %xmm2, %xmm9
    mulsd c_two(%rip), %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm3, %xmm8
    mulsd %xmm8, %xmm8
    mulsd c_1312(%rip), %xmm8
    movsd %xmm8, %xmm6

    movsd %xmm1, %xmm8
    subsd %xmm3, %xmm8
    mulsd %xmm8, %xmm8
    mulsd c_quarter(%rip), %xmm8
    addsd %xmm8, %xmm6

    /* b3 */
    movsd %xmm2, %xmm8
    movsd %xmm3, %xmm9
    mulsd c_two(%rip), %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    mulsd c_1312(%rip), %xmm8
    movsd %xmm8, %xmm7

    movsd %xmm2, %xmm8
    mulsd c_three(%rip), %xmm8
    movsd %xmm3, %xmm9
    mulsd c_four(%rip), %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    mulsd c_quarter(%rip), %xmm8
    addsd %xmm8, %xmm7

    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd absmask(%rip), %xmm8

    movsd %xmm5, %xmm9
    addsd c_1em36(%rip), %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    addsd c_one(%rip), %xmm10

    movsd %xmm6, %xmm9
    addsd c_1em36(%rip), %xmm9
    movsd %xmm8, %xmm11
    divsd %xmm9, %xmm11
    addsd c_one(%rip), %xmm11

    movsd %xmm7, %xmm9
    addsd c_1em36(%rip), %xmm9
    movsd %xmm8, %xmm12
    divsd %xmm9, %xmm12
    addsd c_one(%rip), %xmm12

    /* right weights */
    movsd c_d_r1(%rip), %xmm13
    mulsd %xmm10, %xmm13
    movsd c_d_r2(%rip), %xmm14
    mulsd %xmm11, %xmm14
    movsd c_d_r3(%rip), %xmm9
    mulsd %xmm12, %xmm9

    movsd %xmm13, %xmm5
    addsd %xmm14, %xmm5
    addsd %xmm9, %xmm5

    divsd %xmm5, %xmm13
    divsd %xmm5, %xmm14
    divsd %xmm5, %xmm9

    movsd %xmm0, %xmm6
    mulsd c_two(%rip), %xmm6
    movsd %xmm1, %xmm7
    mulsd c_seven(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd c_eleven(%rip), %xmm7
    addsd %xmm7, %xmm6
    divsd c_six(%rip), %xmm6
    mulsd %xmm13, %xmm6

    movsd %xmm2, %xmm7
    mulsd c_five(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd c_two(%rip), %xmm8
    addsd %xmm8, %xmm7
    subsd %xmm1, %xmm7
    divsd c_six(%rip), %xmm7
    mulsd %xmm14, %xmm7
    addsd %xmm7, %xmm6

    movsd %xmm2, %xmm7
    mulsd c_two(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd c_five(%rip), %xmm8
    addsd %xmm8, %xmm7
    subsd %xmm4, %xmm7
    divsd c_six(%rip), %xmm7
    mulsd %xmm9, %xmm7
    addsd %xmm7, %xmm6

    /* left weights */
    mulsd c_d_l1(%rip), %xmm10
    mulsd c_d_l2(%rip), %xmm11
    mulsd c_d_l3(%rip), %xmm12

    movsd %xmm10, %xmm5
    addsd %xmm11, %xmm5
    addsd %xmm12, %xmm5

    divsd %xmm5, %xmm10
    divsd %xmm5, %xmm11
    divsd %xmm5, %xmm12

    movsd %xmm1, %xmm7
    mulsd c_five(%rip), %xmm7
    movsd %xmm2, %xmm8
    mulsd c_two(%rip), %xmm8
    addsd %xmm8, %xmm7
    subsd %xmm0, %xmm7
    divsd c_six(%rip), %xmm7
    mulsd %xmm10, %xmm7

    movsd %xmm1, %xmm8
    mulsd c_two(%rip), %xmm8
    movsd %xmm2, %xmm9
    mulsd c_five(%rip), %xmm9
    addsd %xmm9, %xmm8
    subsd %xmm3, %xmm8
    divsd c_six(%rip), %xmm8
    mulsd %xmm11, %xmm8
    addsd %xmm8, %xmm7

    movsd %xmm2, %xmm8
    mulsd c_eleven(%rip), %xmm8
    movsd %xmm3, %xmm9
    mulsd c_seven(%rip), %xmm9
    subsd %xmm9, %xmm8
    movsd %xmm4, %xmm9
    mulsd c_two(%rip), %xmm9
    addsd %xmm9, %xmm8
    divsd c_six(%rip), %xmm8
    mulsd %xmm12, %xmm8
    addsd %xmm8, %xmm7

    movsd %xmm15, %xmm8
    mulsd %xmm6, %xmm8
    movsd c_one(%rip), %xmm9
    subsd %xmm15, %xmm9
    movsd %xmm2, %xmm13
    mulsd %xmm9, %xmm13
    addsd %xmm13, %xmm8
    movsd %xmm8, %xmm6

    movsd %xmm15, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm2, %xmm13
    mulsd %xmm9, %xmm13
    addsd %xmm13, %xmm8
    movsd %xmm8, %xmm7

    movsd %xmm6, %xmm8
    subsd %xmm2, %xmm8
    movsd %xmm2, %xmm9
    subsd %xmm7, %xmm9
    mulsd %xmm9, %xmm8
    comisd c_zero(%rip), %xmm8
    ja pb_mono_skip
    movsd %xmm2, %xmm6
    movsd %xmm2, %xmm7
pb_mono_skip:

    cmp $0, %r9
    jne pb_chk_p
    maxsd SMALLDENS_SLOT(%rbp), %xmm6
    maxsd SMALLDENS_SLOT(%rbp), %xmm7
    jmp pb_after_clamp
pb_chk_p:
    cmp $4, %r9
    jne pb_after_clamp
    maxsd SMALLPRES_SLOT(%rbp), %xmm6
    maxsd SMALLPRES_SLOT(%rbp), %xmm7
pb_after_clamp:

    mov RIGHT_BASE_SLOT(%rbp), %rax
    mov %r14, %rdx
    imul $56, %rdx
    add %rax, %rdx
    add %r10, %rdx
    movsd %xmm6, (%rdx)

    mov LEFT_BASE_SLOT(%rbp), %rax
    mov %r14, %rdx
    imul $56, %rdx
    add %rax, %rdx
    add %r10, %rdx
    movsd %xmm7, (%rdx)

    inc %r9
    jmp pb_kloop
pb_kdone:

    inc %r12
    jmp pb_loop
pb_done:

    /* ===================== Phase C: Riemann flux + viscosity ===================== */
    mov $0, %r12
pc_loop:
    mov N_SLOT(%rbp), %rax
    cmp %rax, %r12
    jg pc_done

    mov RIGHT_BASE_SLOT(%rbp), %rax
    mov %r12, %rdx
    imul $56, %rdx
    add %rax, %rdx
    mov %rdx, %r8

    mov LEFT_BASE_SLOT(%rbp), %rax
    lea 1(%r12), %rdx
    imul $56, %rdx
    add %rax, %rdx
    mov %rdx, %r9

    movsd (%r8), %xmm0
    movsd %xmm0, RHO_L(%rbp)
    movsd 8(%r8), %xmm0
    movsd %xmm0, U_L(%rbp)
    movsd 16(%r8), %xmm0
    movsd %xmm0, V_L(%rbp)
    movsd 24(%r8), %xmm0
    movsd %xmm0, W_L(%rbp)
    movsd 32(%r8), %xmm0
    movsd %xmm0, P_L(%rbp)
    movsd 40(%r8), %xmm0
    movsd %xmm0, GAM_L(%rbp)
    movsd 48(%r8), %xmm0
    movsd %xmm0, RE_L(%rbp)

    movsd (%r9), %xmm0
    movsd %xmm0, RHO_R(%rbp)
    movsd 8(%r9), %xmm0
    movsd %xmm0, U_R(%rbp)
    movsd 16(%r9), %xmm0
    movsd %xmm0, V_R(%rbp)
    movsd 24(%r9), %xmm0
    movsd %xmm0, W_R(%rbp)
    movsd 32(%r9), %xmm0
    movsd %xmm0, P_R(%rbp)
    movsd 40(%r9), %xmm0
    movsd %xmm0, GAM_R(%rbp)
    movsd 48(%r9), %xmm0
    movsd %xmm0, RE_R(%rbp)

    movsd RHO_L(%rbp), %xmm0
    comisd c_zero(%rip), %xmm0
    jbe pc_tc1_ok
    comisd TINY_SLOT(%rbp), %xmm0
    jae pc_tc1_ok
    jmp pc_zero
pc_tc1_ok:
    movsd RHO_R(%rbp), %xmm0
    comisd c_zero(%rip), %xmm0
    jbe pc_tc2_ok
    comisd TINY_SLOT(%rbp), %xmm0
    jae pc_tc2_ok
    jmp pc_zero
pc_tc2_ok:
    movsd P_L(%rbp), %xmm0
    comisd c_zero(%rip), %xmm0
    jbe pc_tc3_ok
    comisd TINY_SLOT(%rbp), %xmm0
    jae pc_tc3_ok
    jmp pc_zero
pc_tc3_ok:
    movsd P_R(%rbp), %xmm0
    comisd c_zero(%rip), %xmm0
    jbe pc_tc4_ok
    comisd TINY_SLOT(%rbp), %xmm0
    jae pc_tc4_ok
    jmp pc_zero
pc_tc4_ok:

    movsd GAM_L(%rbp), %xmm0
    mulsd P_L(%rbp), %xmm0
    divsd RHO_L(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, C_L(%rbp)

    movsd GAM_R(%rbp), %xmm0
    mulsd P_R(%rbp), %xmm0
    divsd RHO_R(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, C_R(%rbp)

    movsd U_L(%rbp), %xmm0
    subsd C_L(%rbp), %xmm0
    movsd U_R(%rbp), %xmm1
    subsd C_R(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, SL_V(%rbp)

    movsd U_L(%rbp), %xmm0
    addsd C_L(%rbp), %xmm0
    movsd U_R(%rbp), %xmm1
    addsd C_R(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, SR_V(%rbp)

    movsd U_L(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd V_L(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd W_L(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd c_half(%rip), %xmm0
    mulsd RHO_L(%rbp), %xmm0
    addsd RE_L(%rbp), %xmm0
    movsd %xmm0, E_L(%rbp)

    movsd U_R(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd V_R(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd W_R(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd c_half(%rip), %xmm0
    mulsd RHO_R(%rbp), %xmm0
    addsd RE_R(%rbp), %xmm0
    movsd %xmm0, E_R(%rbp)

    movsd RHO_L(%rbp), %xmm0
    movsd %xmm0, UL0(%rbp)
    movsd RHO_L(%rbp), %xmm0
    mulsd U_L(%rbp), %xmm0
    movsd %xmm0, UL1(%rbp)
    movsd RHO_L(%rbp), %xmm0
    mulsd V_L(%rbp), %xmm0
    movsd %xmm0, UL2(%rbp)
    movsd RHO_L(%rbp), %xmm0
    mulsd W_L(%rbp), %xmm0
    movsd %xmm0, UL3(%rbp)
    movsd E_L(%rbp), %xmm0
    movsd %xmm0, UL4(%rbp)

    movsd RHO_R(%rbp), %xmm0
    movsd %xmm0, UR0(%rbp)
    movsd RHO_R(%rbp), %xmm0
    mulsd U_R(%rbp), %xmm0
    movsd %xmm0, UR1(%rbp)
    movsd RHO_R(%rbp), %xmm0
    mulsd V_R(%rbp), %xmm0
    movsd %xmm0, UR2(%rbp)
    movsd RHO_R(%rbp), %xmm0
    mulsd W_R(%rbp), %xmm0
    movsd %xmm0, UR3(%rbp)
    movsd E_R(%rbp), %xmm0
    movsd %xmm0, UR4(%rbp)

    movsd RHO_L(%rbp), %xmm0
    mulsd U_L(%rbp), %xmm0
    movsd %xmm0, FL0(%rbp)
    movsd %xmm0, %xmm1
    mulsd U_L(%rbp), %xmm1
    addsd P_L(%rbp), %xmm1
    movsd %xmm1, FL1(%rbp)
    movsd FL0(%rbp), %xmm0
    mulsd V_L(%rbp), %xmm0
    movsd %xmm0, FL2(%rbp)
    movsd FL0(%rbp), %xmm0
    mulsd W_L(%rbp), %xmm0
    movsd %xmm0, FL3(%rbp)
    movsd E_L(%rbp), %xmm0
    addsd P_L(%rbp), %xmm0
    mulsd U_L(%rbp), %xmm0
    movsd %xmm0, FL4(%rbp)

    movsd RHO_R(%rbp), %xmm0
    mulsd U_R(%rbp), %xmm0
    movsd %xmm0, FR0(%rbp)
    movsd %xmm0, %xmm1
    mulsd U_R(%rbp), %xmm1
    addsd P_R(%rbp), %xmm1
    movsd %xmm1, FR1(%rbp)
    movsd FR0(%rbp), %xmm0
    mulsd V_R(%rbp), %xmm0
    movsd %xmm0, FR2(%rbp)
    movsd FR0(%rbp), %xmm0
    mulsd W_R(%rbp), %xmm0
    movsd %xmm0, FR3(%rbp)
    movsd E_R(%rbp), %xmm0
    addsd P_R(%rbp), %xmm0
    mulsd U_R(%rbp), %xmm0
    movsd %xmm0, FR4(%rbp)

    mov HYBRID_SLOT(%rbp), %rax
    test %rax, %rax
    jz pc_no_shock_branch
    mov SHOCK_SLOT(%rbp), %rax
    lea (%rax,%r12,8), %rcx
    mov (%rcx), %rcx
    lea 8(%rax,%r12,8), %rdx
    mov (%rdx), %rdx
    test %rcx, %rcx
    jnz pc_hll_branch
    test %rdx, %rdx
    jnz pc_hll_branch
pc_no_shock_branch:
    movsd SL_V(%rbp), %xmm0
    comisd c_zero(%rip), %xmm0
    jae pc_FL_case
    jmp pc_hllc

pc_FL_case:
    COPY5 FL0,FL1,FL2,FL3,FL4,RES0,RES1,RES2,RES3,RES4
    jmp pc_visc

pc_hll_branch:
    movsd SL_V(%rbp), %xmm0
    comisd c_zero(%rip), %xmm0
    ja pc_hll_FL
    movsd SR_V(%rbp), %xmm1
    comisd c_zero(%rip), %xmm1
    jb pc_hll_FR
    HLLBLEND FL0,FR0,UL0,UR0,RES0
    HLLBLEND FL1,FR1,UL1,UR1,RES1
    HLLBLEND FL2,FR2,UL2,UR2,RES2
    HLLBLEND FL3,FR3,UL3,UR3,RES3
    HLLBLEND FL4,FR4,UL4,UR4,RES4
    jmp pc_visc

pc_hll_FL:
    COPY5 FL0,FL1,FL2,FL3,FL4,RES0,RES1,RES2,RES3,RES4
    jmp pc_visc

pc_hll_FR:
    COPY5 FR0,FR1,FR2,FR3,FR4,RES0,RES1,RES2,RES3,RES4
    jmp pc_visc

pc_hllc:
    movsd RHO_R(%rbp), %xmm0
    mulsd U_R(%rbp), %xmm0
    movsd SR_V(%rbp), %xmm1
    subsd U_R(%rbp), %xmm1
    mulsd %xmm1, %xmm0

    movsd RHO_L(%rbp), %xmm2
    mulsd U_L(%rbp), %xmm2
    movsd SL_V(%rbp), %xmm3
    subsd U_L(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0
    addsd P_L(%rbp), %xmm0
    subsd P_R(%rbp), %xmm0

    movsd RHO_R(%rbp), %xmm1
    movsd SR_V(%rbp), %xmm4
    subsd U_R(%rbp), %xmm4
    mulsd %xmm4, %xmm1
    movsd RHO_L(%rbp), %xmm2
    movsd SL_V(%rbp), %xmm4
    subsd U_L(%rbp), %xmm4
    mulsd %xmm4, %xmm2
    subsd %xmm2, %xmm1

    divsd %xmm1, %xmm0
    movsd %xmm0, QS_V(%rbp)

    movsd RHO_L(%rbp), %xmm0
    movsd SL_V(%rbp), %xmm1
    subsd U_L(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd QS_V(%rbp), %xmm1
    subsd U_L(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    addsd P_L(%rbp), %xmm0
    movsd %xmm0, PS_V(%rbp)

    movsd QS_V(%rbp), %xmm0
    comisd c_zero(%rip), %xmm0
    jae pc_hllc_K_L
    movsd SR_V(%rbp), %xmm0
    comisd c_zero(%rip), %xmm0
    jae pc_hllc_K_R
    COPY5 FR0,FR1,FR2,FR3,FR4,RES0,RES1,RES2,RES3,RES4
    jmp pc_visc

pc_hllc_K_L:
    movsd SL_V(%rbp), %xmm0
    movsd %xmm0, SSTAR(%rbp)
    movsd SSTAR(%rbp), %xmm0
    subsd QS_V(%rbp), %xmm0
    movsd %xmm0, DSTAR(%rbp)
    CALC_USK RHO_L,U_L,V_L,W_L,E_L,P_L
    HLLCFIN FL0,USK0,UL0,RES0
    HLLCFIN FL1,USK1,UL1,RES1
    HLLCFIN FL2,USK2,UL2,RES2
    HLLCFIN FL3,USK3,UL3,RES3
    HLLCFIN FL4,USK4,UL4,RES4
    jmp pc_visc

pc_hllc_K_R:
    movsd SR_V(%rbp), %xmm0
    movsd %xmm0, SSTAR(%rbp)
    movsd SSTAR(%rbp), %xmm0
    subsd QS_V(%rbp), %xmm0
    movsd %xmm0, DSTAR(%rbp)
    CALC_USK RHO_R,U_R,V_R,W_R,E_R,P_R
    HLLCFIN FR0,USK0,UR0,RES0
    HLLCFIN FR1,USK1,UR1,RES1
    HLLCFIN FR2,USK2,UR2,RES2
    HLLCFIN FR3,USK3,UR3,RES3
    HLLCFIN FR4,USK4,UR4,RES4
    jmp pc_visc

pc_zero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, RES0(%rbp)
    movsd %xmm0, RES1(%rbp)
    movsd %xmm0, RES2(%rbp)
    movsd %xmm0, RES3(%rbp)
    movsd %xmm0, RES4(%rbp)

pc_visc:
    mov QBASE_SLOT(%rbp), %rax
    lea -1(%r12), %rdx
    imul $56, %rdx
    add %rax, %rdx
    movsd (%rdx), %xmm0
    movsd %xmm0, RA(%rbp)
    movsd 8(%rdx), %xmm0
    movsd %xmm0, UA(%rbp)
    movsd 16(%rdx), %xmm0
    movsd %xmm0, VA(%rbp)
    movsd 24(%rdx), %xmm0
    movsd %xmm0, WA(%rbp)
    movsd 48(%rdx), %xmm0
    movsd %xmm0, REA(%rbp)

    mov QBASE_SLOT(%rbp), %rax
    mov %r12, %rdx
    imul $56, %rdx
    add %rax, %rdx
    movsd (%rdx), %xmm0
    movsd %xmm0, RB(%rbp)
    movsd 8(%rdx), %xmm0
    movsd %xmm0, UB(%rbp)
    movsd 16(%rdx), %xmm0
    movsd %xmm0, VB(%rbp)
    movsd 24(%rdx), %xmm0
    movsd %xmm0, WB(%rbp)
    movsd 48(%rdx), %xmm0
    movsd %xmm0, REB(%rbp)

    movsd UB(%rbp), %xmm0
    subsd UA(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    maxsd c_zero(%rip), %xmm1
    mulsd CVISC_SLOT(%rbp), %xmm1
    movsd %xmm1, NU_V(%rbp)

    movsd RA(%rbp), %xmm0
    movsd %xmm0, CA0(%rbp)
    movsd RA(%rbp), %xmm0
    mulsd UA(%rbp), %xmm0
    movsd %xmm0, CA1(%rbp)
    movsd RA(%rbp), %xmm0
    mulsd VA(%rbp), %xmm0
    movsd %xmm0, CA2(%rbp)
    movsd RA(%rbp), %xmm0
    mulsd WA(%rbp), %xmm0
    movsd %xmm0, CA3(%rbp)
    movsd UA(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd VA(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd WA(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd c_half(%rip), %xmm0
    mulsd RA(%rbp), %xmm0
    addsd REA(%rbp), %xmm0
    movsd %xmm0, CA4(%rbp)

    movsd RB(%rbp), %xmm0
    movsd %xmm0, CB0(%rbp)
    movsd RB(%rbp), %xmm0
    mulsd UB(%rbp), %xmm0
    movsd %xmm0, CB1(%rbp)
    movsd RB(%rbp), %xmm0
    mulsd VB(%rbp), %xmm0
    movsd %xmm0, CB2(%rbp)
    movsd RB(%rbp), %xmm0
    mulsd WB(%rbp), %xmm0
    movsd %xmm0, CB3(%rbp)
    movsd UB(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd VB(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd WB(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd c_half(%rip), %xmm0
    mulsd RB(%rbp), %xmm0
    addsd REB(%rbp), %xmm0
    movsd %xmm0, CB4(%rbp)

    mov FLUX_SLOT(%rbp), %rax
    mov %r12, %rdx
    imul $40, %rdx
    add %rax, %rdx

    movsd CA0(%rbp), %xmm0
    subsd CB0(%rbp), %xmm0
    mulsd NU_V(%rbp), %xmm0
    addsd RES0(%rbp), %xmm0
    movsd %xmm0, (%rdx)

    movsd CA1(%rbp), %xmm0
    subsd CB1(%rbp), %xmm0
    mulsd NU_V(%rbp), %xmm0
    addsd RES1(%rbp), %xmm0
    movsd %xmm0, 8(%rdx)

    movsd CA2(%rbp), %xmm0
    subsd CB2(%rbp), %xmm0
    mulsd NU_V(%rbp), %xmm0
    addsd RES2(%rbp), %xmm0
    movsd %xmm0, 16(%rdx)

    movsd CA3(%rbp), %xmm0
    subsd CB3(%rbp), %xmm0
    mulsd NU_V(%rbp), %xmm0
    addsd RES3(%rbp), %xmm0
    movsd %xmm0, 24(%rdx)

    movsd CA4(%rbp), %xmm0
    subsd CB4(%rbp), %xmm0
    mulsd NU_V(%rbp), %xmm0
    addsd RES4(%rbp), %xmm0
    movsd %xmm0, 32(%rdx)

    inc %r12
    jmp pc_loop
pc_done:

    lea -40(%rbp), %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size spark_faceflux, .-spark_faceflux
