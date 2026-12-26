/* call-id: 244353 */
.text
.globl ni_faceflux
.type ni_faceflux,@function

.set QSTRIDE, 56

.set OFF_N,         -8
.set OFF_Q,         -16
.set OFF_SHOCK,     -24
.set OFF_HYBRID,    -32
.set OFF_TINY,      -40
.set OFF_SMALLDENS, -48
.set OFF_SMALLPRES, -56
.set OFF_CVISC,     -64
.set OFF_FLUX,      -72
.set OFF_F,         -80
.set OFF_H,         -88
.set OFF_VAR,       -96

.set OFF_QPA,       -160
.set OFF_QMB,       -240

.set OFF_VL,        -320
.set OFF_VR,        -400

.set OFF_FRESULT,   -440

.set OFF_NU,        -448
.set OFF_WA,        -512
.set OFF_WB,        -576

.set OFF_R_RHOL, -600
.set OFF_R_UL,   -608
.set OFF_R_VL,   -616
.set OFF_R_WL,   -624
.set OFF_R_PL,   -632
.set OFF_R_GL,   -640
.set OFF_R_EPL,  -648
.set OFF_R_RHOR, -656
.set OFF_R_UR,   -664
.set OFF_R_VR,   -672
.set OFF_R_WR,   -680
.set OFF_R_PR,   -688
.set OFF_R_GR,   -696
.set OFF_R_EPR,  -704

.set OFF_R_CL,   -712
.set OFF_R_CR,   -720
.set OFF_R_SL,   -728
.set OFF_R_SR,   -736
.set OFF_R_EL,   -744
.set OFF_R_ER,   -752
.set OFF_R_QSTAR,-760
.set OFF_R_PSTAR,-768

.set OFF_R_FL0,  -776
.set OFF_R_FL1,  -784
.set OFF_R_FL2,  -792
.set OFF_R_FL3,  -800
.set OFF_R_FL4,  -808

.set OFF_R_FR0,  -816
.set OFF_R_FR1,  -824
.set OFF_R_FR2,  -832
.set OFF_R_FR3,  -840
.set OFF_R_FR4,  -848

.set OFF_R_NL,   -856
.set OFF_R_DL,   -864
.set OFF_R_NR,   -872
.set OFF_R_DR,   -880

.set OFF_R_RSL,  -888
.set OFF_R_MSL,  -896
.set OFF_R_VSL,  -904
.set OFF_R_WSL,  -912
.set OFF_R_ESL,  -920

.set OFF_R_RSR,  -928
.set OFF_R_MSR,  -936
.set OFF_R_VSR,  -944
.set OFF_R_WSR,  -952
.set OFF_R_ESR,  -960

.set OFF_R_UL0,  -968
.set OFF_R_UR0,  -976

.set OFF_R_TMP,  -984

.set OFF_X_QM2,  -1000
.set OFF_X_QM1,  -1008
.set OFF_X_Q0,   -1016
.set OFF_X_QP1,  -1024
.set OFF_X_QP2,  -1032
.set OFF_X_P1,   -1040
.set OFF_X_P2,   -1048
.set OFF_X_P3,   -1056
.set OFF_X_B1,   -1064
.set OFF_X_B2,   -1072
.set OFF_X_B3,   -1080
.set OFF_X_TAU,  -1088
.set OFF_X_A1,   -1096
.set OFF_X_A2,   -1104
.set OFF_X_A3,   -1112
.set OFF_X_ASUM, -1120
.set OFF_X_FC,   -1128

.set OFF_FCA,    -1136
.set OFF_FCB,    -1144

.set OFF_SAVE_RDI, -1152
.set OFF_SAVE_RSI, -1160
.set OFF_SAVE_RDX, -1168
.set OFF_SAVE_RCX, -1176
.set OFF_SAVE_R8,  -1184
.set OFF_SAVE_R9,  -1192

.set FRAME_SIZE, 1280

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $FRAME_SIZE, %rsp
    and $-32, %rsp

    mov %rdi, OFF_N(%rbp)
    mov %rsi, OFF_Q(%rbp)
    mov %rdx, OFF_SHOCK(%rbp)
    mov %rcx, OFF_HYBRID(%rbp)
    movsd %xmm0, OFF_TINY(%rbp)
    movsd %xmm1, OFF_SMALLDENS(%rbp)
    movsd %xmm2, OFF_SMALLPRES(%rbp)
    movsd %xmm3, OFF_CVISC(%rbp)
    mov %r8, OFF_FLUX(%rbp)

    movq $0, OFF_F(%rbp)
.face_loop:
    mov OFF_F(%rbp), %rax
    cmp OFF_N(%rbp), %rax
    jg .face_loop_end

    mov OFF_F(%rbp), %rdi
    dec %rdi
    call compute_fC
    movsd %xmm0, OFF_FCA(%rbp)

    mov OFF_F(%rbp), %rdi
    call compute_fC
    movsd %xmm0, OFF_FCB(%rbp)

    movq $0, OFF_VAR(%rbp)
.recon_loop:
    mov OFF_VAR(%rbp), %rax
    cmp $7, %rax
    jge .recon_done

    mov OFF_F(%rbp), %rdi
    dec %rdi
    mov OFF_VAR(%rbp), %rsi
    movsd OFF_FCA(%rbp), %xmm0
    call compute_Qp
    mov OFF_VAR(%rbp), %rcx
    imul $8, %rcx
    mov $OFF_QPA, %rax
    sub %rcx, %rax
    movsd %xmm0, (%rbp,%rax)

    mov OFF_F(%rbp), %rdi
    mov OFF_VAR(%rbp), %rsi
    movsd OFF_FCB(%rbp), %xmm0
    call compute_Qm
    mov OFF_VAR(%rbp), %rcx
    imul $8, %rcx
    mov $OFF_QMB, %rax
    sub %rcx, %rax
    movsd %xmm0, (%rbp,%rax)

    mov OFF_VAR(%rbp), %rax
    inc %rax
    mov %rax, OFF_VAR(%rbp)
    jmp .recon_loop
.recon_done:

    movq $0, OFF_VAR(%rbp)
.limiter_loop:
    mov OFF_VAR(%rbp), %rax
    cmp $7, %rax
    jge .limiter_done

    mov OFF_F(%rbp), %rdi
    dec %rdi
    mov OFF_VAR(%rbp), %rsi
    movsd OFF_FCA(%rbp), %xmm0
    call compute_Qm
    mov OFF_VAR(%rbp), %rcx
    imul $8, %rcx
    mov $OFF_QPA, %rax
    sub %rcx, %rax
    movsd (%rbp,%rax), %xmm1
    mov OFF_F(%rbp), %rdi
    dec %rdi
    mov OFF_VAR(%rbp), %rsi
    call get_q0
    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3
    movsd %xmm2, %xmm4
    subsd %xmm0, %xmm4
    mulsd %xmm4, %xmm3
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm3
    ja .limiter_A_keep
    movsd %xmm2, %xmm1
.limiter_A_keep:
    mov OFF_VAR(%rbp), %rcx
    imul $8, %rcx
    mov $OFF_QPA, %rax
    sub %rcx, %rax
    movsd %xmm1, (%rbp,%rax)

    mov OFF_F(%rbp), %rdi
    mov OFF_VAR(%rbp), %rsi
    movsd OFF_FCB(%rbp), %xmm0
    call compute_Qp
    mov OFF_VAR(%rbp), %rcx
    imul $8, %rcx
    mov $OFF_QMB, %rax
    sub %rcx, %rax
    movsd (%rbp,%rax), %xmm1
    mov OFF_F(%rbp), %rdi
    mov OFF_VAR(%rbp), %rsi
    call get_q0
    movsd %xmm0, %xmm3
    subsd %xmm2, %xmm3
    movsd %xmm2, %xmm4
    subsd %xmm1, %xmm4
    mulsd %xmm4, %xmm3
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm3
    ja .limiter_B_keep
    movsd %xmm2, %xmm1
.limiter_B_keep:
    mov OFF_VAR(%rbp), %rcx
    imul $8, %rcx
    mov $OFF_QMB, %rax
    sub %rcx, %rax
    movsd %xmm1, (%rbp,%rax)

    mov OFF_VAR(%rbp), %rax
    inc %rax
    mov %rax, OFF_VAR(%rbp)
    jmp .limiter_loop
.limiter_done:

    movq $0, OFF_VAR(%rbp)
.copy_loop:
    mov OFF_VAR(%rbp), %rax
    cmp $7, %rax
    jge .copy_done
    mov OFF_VAR(%rbp), %rcx
    imul $8, %rcx
    mov $OFF_QPA, %rax
    sub %rcx, %rax
    movsd (%rbp,%rax), %xmm0
    mov $OFF_VL, %rax
    sub %rcx, %rax
    movsd %xmm0, (%rbp,%rax)

    mov $OFF_QMB, %rax
    sub %rcx, %rax
    movsd (%rbp,%rax), %xmm0
    mov $OFF_VR, %rax
    sub %rcx, %rax
    movsd %xmm0, (%rbp,%rax)
    mov OFF_VAR(%rbp), %rax
    inc %rax
    mov %rax, OFF_VAR(%rbp)
    jmp .copy_loop
.copy_done:

    movsd OFF_VL(%rbp), %xmm0
    movsd OFF_SMALLDENS(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_VL(%rbp)
    mov $(OFF_VL-32), %rax
    movsd (%rbp,%rax), %xmm0
    movsd OFF_SMALLPRES(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rbp,%rax)

    movsd OFF_VR(%rbp), %xmm0
    movsd OFF_SMALLDENS(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_VR(%rbp)
    mov $(OFF_VR-32), %rax
    movsd (%rbp,%rax), %xmm0
    movsd OFF_SMALLPRES(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rbp,%rax)

    mov OFF_SHOCK(%rbp), %rdx
    mov OFF_F(%rbp), %rax
    mov (%rdx,%rax,4), %ecx
    mov OFF_F(%rbp), %rax
    inc %rax
    mov (%rdx,%rax,4), %r9d
    or %r9d, %ecx
    mov %ecx, OFF_H(%rbp)

    lea OFF_VL(%rbp), %rdi
    lea OFF_VR(%rbp), %rsi
    call riemann_flux

    mov OFF_Q(%rbp), %rsi
    mov OFF_F(%rbp), %rax
    dec %rax
    add $3, %rax
    imul $QSTRIDE, %rax
    lea (%rsi,%rax), %r8
    mov OFF_F(%rbp), %rax
    add $3, %rax
    imul $QSTRIDE, %rax
    lea (%rsi,%rax), %r9

    movsd 8(%r8), %xmm0
    movsd 8(%r9), %xmm1
    subsd %xmm1, %xmm0
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm0
    movsd OFF_CVISC(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, OFF_NU(%rbp)

    lea OFF_WA(%rbp), %rdi
    mov %r8, %rsi
    call compute_W
    lea OFF_WB(%rbp), %rdi
    mov %r9, %rsi
    call compute_W

    mov OFF_FLUX(%rbp), %r10
    mov OFF_F(%rbp), %rax
    imul $5, %rax
    lea (%r10,%rax,8), %r10

    movq $0, OFF_VAR(%rbp)
.visc_loop:
    mov OFF_VAR(%rbp), %rcx
    cmp $5, %rcx
    jge .visc_done
    mov %rcx, %rax
    imul $8, %rax
    mov $OFF_FRESULT, %r11
    add %rax, %r11
    movsd (%rbp,%r11), %xmm0
    mov $OFF_WA, %r11
    add %rax, %r11
    movsd (%rbp,%r11), %xmm1
    mov $OFF_WB, %r11
    add %rax, %r11
    movsd (%rbp,%r11), %xmm2
    subsd %xmm2, %xmm1
    movsd OFF_NU(%rbp), %xmm3
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10,%rcx,8)
    mov OFF_VAR(%rbp), %rax
    inc %rax
    mov %rax, OFF_VAR(%rbp)
    jmp .visc_loop
.visc_done:

    mov OFF_F(%rbp), %rax
    inc %rax
    mov %rax, OFF_F(%rbp)
    jmp .face_loop
.face_loop_end:

    add $FRAME_SIZE, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

/* get_q0: rdi = cell C, rsi = variable index v. Returns xmm0 = q[C][v]. */
get_q0:
    mov OFF_Q(%rbp), %rax
    mov %rdi, %rdx
    add $3, %rdx
    imul $QSTRIDE, %rdx
    lea (%rax,%rdx), %rax
    movsd (%rax,%rsi,8), %xmm0
    ret

/* compute_W: rdi = dest ptr, rsi = ptr to cell raw data (7 doubles)
   dest = (rho, rho*u, rho*v, rho*w, Ev) */
compute_W:
    movsd 0(%rsi), %xmm0
    movsd 8(%rsi), %xmm1
    movsd 16(%rsi), %xmm2
    movsd 24(%rsi), %xmm3
    movsd 48(%rsi), %xmm4

    movsd %xmm0, 0(%rdi)
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 8(%rdi)
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 16(%rdi)
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 24(%rdi)

    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm0, %xmm6
    mulsd half_const(%rip), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 32(%rdi)
    ret

/* compute_fC: rdi = cell index C. Returns xmm0 = f_C.
   Uses only rax, r8, r9, r10, r11 as scratch (all caller-saved). */
compute_fC:
    mov OFF_Q(%rbp), %rsi
    mov %rdi, %rax
    add $3, %rax
    imul $QSTRIDE, %rax
    lea (%rsi,%rax), %r8

    mov %rdi, %rax
    add $1, %rax
    add $3, %rax
    imul $QSTRIDE, %rax
    lea (%rsi,%rax), %r9

    mov %rdi, %rax
    sub $1, %rax
    add $3, %rax
    imul $QSTRIDE, %rax
    lea (%rsi,%rax), %r10

    mov %rdi, %rax
    add $2, %rax
    add $3, %rax
    imul $QSTRIDE, %rax
    lea (%rsi,%rax), %r11

    movsd 32(%r9), %xmm0
    movsd 32(%r10), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, %xmm2
    xorpd %xmm3, %xmm3
    subsd %xmm2, %xmm3
    maxsd %xmm3, %xmm0
    movsd %xmm0, OFF_R_TMP(%rbp)   /* DeltaP_C, saved so we can reuse regs */

    /* need C+2 and C-2 pointers; r11 currently holds C+2 */
    movsd 32(%r11), %xmm1
    /* compute C-2 pointer into r9 (no longer needed) */
    mov %rdi, %rax
    sub $2, %rax
    add $3, %rax
    imul $QSTRIDE, %rax
    lea (%rsi,%rax), %r9
    movsd 32(%r9), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, %xmm3
    xorpd %xmm4, %xmm4
    subsd %xmm3, %xmm4
    maxsd %xmm4, %xmm1
    movsd eta_const(%rip), %xmm2
    maxsd %xmm2, %xmm1
    /* xmm1 = max(eta, |p_{C+2}-p_{C-2}|) */

    movsd OFF_R_TMP(%rbp), %xmm0
    movsd %xmm0, %xmm5
    divsd %xmm1, %xmm5
    /* xmm5 = b_C */

    /* recompute C pointer into r8 (still valid) */
    movsd 40(%r8), %xmm6
    movsd 32(%r8), %xmm7
    mulsd %xmm7, %xmm6
    movsd %xmm0, %xmm8
    divsd %xmm6, %xmm8
    /* xmm8 = Z_C */

    movsd c085(%rip), %xmm9
    subsd %xmm5, %xmm9
    mulsd inv010(%rip), %xmm9
    xorpd %xmm10, %xmm10
    maxsd %xmm10, %xmm9
    movsd one_const(%rip), %xmm10
    minsd %xmm10, %xmm9
    /* xmm9 = a_C */

    movsd c075(%rip), %xmm11
    subsd %xmm8, %xmm11
    mulsd inv050(%rip), %xmm11
    xorpd %xmm12, %xmm12
    maxsd %xmm12, %xmm11
    movsd one_const(%rip), %xmm12
    minsd %xmm12, %xmm11
    /* xmm11 = min(1,(0.75-Z)/0.5) */

    movsd %xmm9, %xmm13
    maxsd %xmm11, %xmm13
    /* xmm13 = candidate f_C (if u_{C+1} < u_C) */

    /* recompute C+1 pointer into r10 */
    mov %rdi, %rax
    add $1, %rax
    add $3, %rax
    imul $QSTRIDE, %rax
    lea (%rsi,%rax), %r10

    movsd 8(%r10), %xmm14
    movsd 8(%r8), %xmm15
    comisd %xmm15, %xmm14
    jb .fc_use_candidate
    movsd one_const(%rip), %xmm0
    ret
.fc_use_candidate:
    movsd %xmm13, %xmm0
    ret

/* compute_Qp: rdi = cell C index, rsi = variable index, xmm0 = f_C.
   Returns xmm0 = Q+_C for variable rsi (before cross-cell limiter). */
compute_Qp:
    movsd %xmm0, OFF_X_FC(%rbp)
    mov OFF_Q(%rbp), %r8
    mov %rdi, %r9
    mov %rsi, %r10

    mov %r9, %rax
    sub $2, %rax
    add $3, %rax
    imul $QSTRIDE, %rax
    lea (%r8,%rax), %r11
    movsd (%r11,%r10,8), %xmm1
    movsd %xmm1, OFF_X_QM2(%rbp)

    mov %r9, %rax
    sub $1, %rax
    add $3, %rax
    imul $QSTRIDE, %rax
    lea (%r8,%rax), %r11
    movsd (%r11,%r10,8), %xmm2
    movsd %xmm2, OFF_X_QM1(%rbp)

    mov %r9, %rax
    add $3, %rax
    imul $QSTRIDE, %rax
    lea (%r8,%rax), %r11
    movsd (%r11,%r10,8), %xmm3
    movsd %xmm3, OFF_X_Q0(%rbp)

    mov %r9, %rax
    add $1, %rax
    add $3, %rax
    imul $QSTRIDE, %rax
    lea (%r8,%rax), %r11
    movsd (%r11,%r10,8), %xmm4
    movsd %xmm4, OFF_X_QP1(%rbp)

    mov %r9, %rax
    add $2, %rax
    add $3, %rax
    imul $QSTRIDE, %rax
    lea (%r8,%rax), %r11
    movsd (%r11,%r10,8), %xmm5
    movsd %xmm5, OFF_X_QP2(%rbp)

    /* P1 = 1/3 qm2 - 7/6 qm1 + 11/6 q0 */
    movsd %xmm1, %xmm6
    mulsd c1_3(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd c7_6(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd c11_6(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, OFF_X_P1(%rbp)

    /* P2 = -1/6 qm1 + 5/6 q0 + 1/3 qp1 */
    movsd %xmm2, %xmm6
    mulsd cneg1_6(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd c5_6(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm4, %xmm7
    mulsd c1_3(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, OFF_X_P2(%rbp)

    /* P3 = 1/3 q0 + 5/6 qp1 - 1/6 qp2 */
    movsd %xmm3, %xmm6
    mulsd c1_3(%rip), %xmm6
    movsd %xmm4, %xmm7
    mulsd c5_6(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm5, %xmm7
    mulsd cneg1_6(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, OFF_X_P3(%rbp)

    /* beta1 = 13/12*(qm2-2qm1+q0)^2 + 1/4*(qm2-4qm1+3q0)^2 */
    movsd %xmm1, %xmm6
    subsd %xmm2, %xmm6
    subsd %xmm2, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd c13_12(%rip), %xmm6
    movsd %xmm1, %xmm7
    movsd %xmm2, %xmm8
    mulsd c4_0(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    mulsd c3_0(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm7, %xmm7
    mulsd c1_4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, OFF_X_B1(%rbp)

    /* beta2 = 13/12*(qm1-2q0+qp1)^2 + 1/4*(qm1-qp1)^2 */
    movsd %xmm2, %xmm6
    subsd %xmm3, %xmm6
    subsd %xmm3, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd c13_12(%rip), %xmm6
    movsd %xmm2, %xmm7
    subsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    mulsd c1_4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, OFF_X_B2(%rbp)

    /* beta3 = 13/12*(q0-2qp1+qp2)^2 + 1/4*(3q0-4qp1+qp2)^2 */
    movsd %xmm3, %xmm6
    subsd %xmm4, %xmm6
    subsd %xmm4, %xmm6
    addsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    mulsd c13_12(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd c3_0(%rip), %xmm7
    movsd %xmm4, %xmm8
    mulsd c4_0(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    mulsd c1_4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, OFF_X_B3(%rbp)

    movsd OFF_X_B1(%rbp), %xmm0
    movsd OFF_X_B3(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, %xmm2
    xorpd %xmm3, %xmm3
    subsd %xmm2, %xmm3
    maxsd %xmm3, %xmm0
    movsd %xmm0, OFF_X_TAU(%rbp)

    movsd OFF_X_B1(%rbp), %xmm1
    addsd eps36(%rip), %xmm1
    movsd OFF_X_TAU(%rbp), %xmm2
    divsd %xmm1, %xmm2
    addsd one_const(%rip), %xmm2
    mulsd gp1(%rip), %xmm2
    movsd %xmm2, OFF_X_A1(%rbp)

    movsd OFF_X_B2(%rbp), %xmm1
    addsd eps36(%rip), %xmm1
    movsd OFF_X_TAU(%rbp), %xmm2
    divsd %xmm1, %xmm2
    addsd one_const(%rip), %xmm2
    mulsd gp2(%rip), %xmm2
    movsd %xmm2, OFF_X_A2(%rbp)

    movsd OFF_X_B3(%rbp), %xmm1
    addsd eps36(%rip), %xmm1
    movsd OFF_X_TAU(%rbp), %xmm2
    divsd %xmm1, %xmm2
    addsd one_const(%rip), %xmm2
    mulsd gp3(%rip), %xmm2
    movsd %xmm2, OFF_X_A3(%rbp)

    movsd OFF_X_A1(%rbp), %xmm0
    addsd OFF_X_A2(%rbp), %xmm0
    addsd OFF_X_A3(%rbp), %xmm0
    movsd %xmm0, OFF_X_ASUM(%rbp)

    movsd OFF_X_A1(%rbp), %xmm0
    divsd OFF_X_ASUM(%rbp), %xmm0
    movsd OFF_X_A2(%rbp), %xmm1
    divsd OFF_X_ASUM(%rbp), %xmm1
    movsd OFF_X_A3(%rbp), %xmm2
    divsd OFF_X_ASUM(%rbp), %xmm2

    movsd OFF_X_P1(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    movsd OFF_X_P2(%rbp), %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    movsd OFF_X_P3(%rbp), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3

    movsd OFF_X_FC(%rbp), %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm5, %xmm6
    movsd one_const(%rip), %xmm7
    subsd %xmm5, %xmm7
    movsd OFF_X_Q0(%rbp), %xmm9
    mulsd %xmm9, %xmm7
    addsd %xmm7, %xmm6

    movsd %xmm6, %xmm0
    ret

/* compute_Qm: same stencil as Qp, returns Q-_C raw. */
compute_Qm:
    movsd %xmm0, OFF_X_FC(%rbp)
    mov OFF_Q(%rbp), %r8
    mov %rdi, %r9
    mov %rsi, %r10

    mov %r9, %rax
    sub $2, %rax
    add $3, %rax
    imul $QSTRIDE, %rax
    lea (%r8,%rax), %r11
    movsd (%r11,%r10,8), %xmm1
    movsd %xmm1, OFF_X_QM2(%rbp)

    mov %r9, %rax
    sub $1, %rax
    add $3, %rax
    imul $QSTRIDE, %rax
    lea (%r8,%rax), %r11
    movsd (%r11,%r10,8), %xmm2
    movsd %xmm2, OFF_X_QM1(%rbp)

    mov %r9, %rax
    add $3, %rax
    imul $QSTRIDE, %rax
    lea (%r8,%rax), %r11
    movsd (%r11,%r10,8), %xmm3
    movsd %xmm3, OFF_X_Q0(%rbp)

    mov %r9, %rax
    add $1, %rax
    add $3, %rax
    imul $QSTRIDE, %rax
    lea (%r8,%rax), %r11
    movsd (%r11,%r10,8), %xmm4
    movsd %xmm4, OFF_X_QP1(%rbp)

    mov %r9, %rax
    add $2, %rax
    add $3, %rax
    imul $QSTRIDE, %rax
    lea (%r8,%rax), %r11
    movsd (%r11,%r10,8), %xmm5
    movsd %xmm5, OFF_X_QP2(%rbp)

    /* M1 = -1/6 qm2 + 5/6 qm1 + 1/3 q0 */
    movsd %xmm1, %xmm6
    mulsd cneg1_6(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd c5_6(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd c1_3(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, OFF_X_P1(%rbp)

    /* M2 = 1/3 qm1 + 5/6 q0 - 1/6 qp1 */
    movsd %xmm2, %xmm6
    mulsd c1_3(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd c5_6(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm4, %xmm7
    mulsd cneg1_6(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, OFF_X_P2(%rbp)

    /* M3 = 11/6 q0 - 7/6 qp1 + 1/3 qp2 */
    movsd %xmm3, %xmm6
    mulsd c11_6(%rip), %xmm6
    movsd %xmm4, %xmm7
    mulsd c7_6(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm5, %xmm7
    mulsd c1_3(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, OFF_X_P3(%rbp)

    movsd %xmm1, %xmm6
    subsd %xmm2, %xmm6
    subsd %xmm2, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd c13_12(%rip), %xmm6
    movsd %xmm1, %xmm7
    movsd %xmm2, %xmm8
    mulsd c4_0(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    mulsd c3_0(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm7, %xmm7
    mulsd c1_4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, OFF_X_B1(%rbp)

    movsd %xmm2, %xmm6
    subsd %xmm3, %xmm6
    subsd %xmm3, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd c13_12(%rip), %xmm6
    movsd %xmm2, %xmm7
    subsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    mulsd c1_4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, OFF_X_B2(%rbp)

    movsd %xmm3, %xmm6
    subsd %xmm4, %xmm6
    subsd %xmm4, %xmm6
    addsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    mulsd c13_12(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd c3_0(%rip), %xmm7
    movsd %xmm4, %xmm8
    mulsd c4_0(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    mulsd c1_4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, OFF_X_B3(%rbp)

    movsd OFF_X_B1(%rbp), %xmm0
    movsd OFF_X_B3(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, %xmm2
    xorpd %xmm3, %xmm3
    subsd %xmm2, %xmm3
    maxsd %xmm3, %xmm0
    movsd %xmm0, OFF_X_TAU(%rbp)

    /* g^- = (0.3, 0.6, 0.1) */
    movsd OFF_X_B1(%rbp), %xmm1
    addsd eps36(%rip), %xmm1
    movsd OFF_X_TAU(%rbp), %xmm2
    divsd %xmm1, %xmm2
    addsd one_const(%rip), %xmm2
    mulsd gm1(%rip), %xmm2
    movsd %xmm2, OFF_X_A1(%rbp)

    movsd OFF_X_B2(%rbp), %xmm1
    addsd eps36(%rip), %xmm1
    movsd OFF_X_TAU(%rbp), %xmm2
    divsd %xmm1, %xmm2
    addsd one_const(%rip), %xmm2
    mulsd gm2(%rip), %xmm2
    movsd %xmm2, OFF_X_A2(%rbp)

    movsd OFF_X_B3(%rbp), %xmm1
    addsd eps36(%rip), %xmm1
    movsd OFF_X_TAU(%rbp), %xmm2
    divsd %xmm1, %xmm2
    addsd one_const(%rip), %xmm2
    mulsd gm3(%rip), %xmm2
    movsd %xmm2, OFF_X_A3(%rbp)

    movsd OFF_X_A1(%rbp), %xmm0
    addsd OFF_X_A2(%rbp), %xmm0
    addsd OFF_X_A3(%rbp), %xmm0
    movsd %xmm0, OFF_X_ASUM(%rbp)

    movsd OFF_X_A1(%rbp), %xmm0
    divsd OFF_X_ASUM(%rbp), %xmm0
    movsd OFF_X_A2(%rbp), %xmm1
    divsd OFF_X_ASUM(%rbp), %xmm1
    movsd OFF_X_A3(%rbp), %xmm2
    divsd OFF_X_ASUM(%rbp), %xmm2

    movsd OFF_X_P1(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    movsd OFF_X_P2(%rbp), %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    movsd OFF_X_P3(%rbp), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3

    movsd OFF_X_FC(%rbp), %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm5, %xmm6
    movsd one_const(%rip), %xmm7
    subsd %xmm5, %xmm7
    movsd OFF_X_Q0(%rbp), %xmm9
    mulsd %xmm9, %xmm7
    addsd %xmm7, %xmm6

    movsd %xmm6, %xmm0
    ret

/* riemann_flux: rdi = V_L ptr (7 doubles), rsi = V_R ptr (7 doubles).
   Writes result into OFF_FRESULT..+40.
   Uses only caller-saved scratch regs (rax, rcx, rdx, r8-r11). */
riemann_flux:
    mov %rdi, OFF_SAVE_RDI(%rbp)
    mov %rsi, OFF_SAVE_RSI(%rbp)

    mov OFF_SAVE_RDI(%rbp), %r8
    movsd 0(%r8), %xmm0
    movsd %xmm0, OFF_R_RHOL(%rbp)
    movsd 8(%r8), %xmm0
    movsd %xmm0, OFF_R_UL(%rbp)
    movsd 16(%r8), %xmm0
    movsd %xmm0, OFF_R_VL(%rbp)
    movsd 24(%r8), %xmm0
    movsd %xmm0, OFF_R_WL(%rbp)
    movsd 32(%r8), %xmm0
    movsd %xmm0, OFF_R_PL(%rbp)
    movsd 40(%r8), %xmm0
    movsd %xmm0, OFF_R_GL(%rbp)
    movsd 48(%r8), %xmm0
    movsd %xmm0, OFF_R_EPL(%rbp)

    mov OFF_SAVE_RSI(%rbp), %r8
    movsd 0(%r8), %xmm0
    movsd %xmm0, OFF_R_RHOR(%rbp)
    movsd 8(%r8), %xmm0
    movsd %xmm0, OFF_R_UR(%rbp)
    movsd 16(%r8), %xmm0
    movsd %xmm0, OFF_R_VR(%rbp)
    movsd 24(%r8), %xmm0
    movsd %xmm0, OFF_R_WR(%rbp)
    movsd 32(%r8), %xmm0
    movsd %xmm0, OFF_R_PR(%rbp)
    movsd 40(%r8), %xmm0
    movsd %xmm0, OFF_R_GR(%rbp)
    movsd 48(%r8), %xmm0
    movsd %xmm0, OFF_R_EPR(%rbp)

    mov $0, %r9d
    xorpd %xmm1, %xmm1
    movsd OFF_TINY(%rbp), %xmm0
    movsd %xmm0, OFF_X_FC(%rbp)

    movsd OFF_R_RHOL(%rbp), %xmm2
    comisd %xmm1, %xmm2
    jbe .rf_c1
    comisd OFF_X_FC(%rbp), %xmm2
    jae .rf_c1
    mov $1, %r9d
.rf_c1:
    movsd OFF_R_RHOR(%rbp), %xmm2
    comisd %xmm1, %xmm2
    jbe .rf_c2
    comisd OFF_X_FC(%rbp), %xmm2
    jae .rf_c2
    mov $1, %r9d
.rf_c2:
    movsd OFF_R_PL(%rbp), %xmm2
    comisd %xmm1, %xmm2
    jbe .rf_c3
    comisd OFF_X_FC(%rbp), %xmm2
    jae .rf_c3
    mov $1, %r9d
.rf_c3:
    movsd OFF_R_PR(%rbp), %xmm2
    comisd %xmm1, %xmm2
    jbe .rf_c4
    comisd OFF_X_FC(%rbp), %xmm2
    jae .rf_c4
    mov $1, %r9d
.rf_c4:
    cmp $1, %r9d
    je .rf_zero_flux

    movsd OFF_R_GL(%rbp), %xmm0
    mulsd OFF_R_PL(%rbp), %xmm0
    divsd OFF_R_RHOL(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, OFF_R_CL(%rbp)

    movsd OFF_R_GR(%rbp), %xmm0
    mulsd OFF_R_PR(%rbp), %xmm0
    divsd OFF_R_RHOR(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, OFF_R_CR(%rbp)

    movsd OFF_R_UL(%rbp), %xmm0
    subsd OFF_R_CL(%rbp), %xmm0
    movsd OFF_R_UR(%rbp), %xmm1
    subsd OFF_R_CR(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, OFF_R_SL(%rbp)

    movsd OFF_R_UL(%rbp), %xmm0
    addsd OFF_R_CL(%rbp), %xmm0
    movsd OFF_R_UR(%rbp), %xmm1
    addsd OFF_R_CR(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_R_SR(%rbp)

    movsd OFF_R_UL(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd OFF_R_VL(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd OFF_R_WL(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd OFF_R_RHOL(%rbp), %xmm0
    mulsd half_const(%rip), %xmm0
    addsd OFF_R_EPL(%rbp), %xmm0
    movsd %xmm0, OFF_R_EL(%rbp)

    movsd OFF_R_UR(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd OFF_R_VR(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd OFF_R_WR(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd OFF_R_RHOR(%rbp), %xmm0
    mulsd half_const(%rip), %xmm0
    addsd OFF_R_EPR(%rbp), %xmm0
    movsd %xmm0, OFF_R_ER(%rbp)

    movsd OFF_R_RHOL(%rbp), %xmm0
    mulsd OFF_R_UL(%rbp), %xmm0
    movsd %xmm0, OFF_R_UL0(%rbp)

    movsd OFF_R_RHOR(%rbp), %xmm0
    mulsd OFF_R_UR(%rbp), %xmm0
    movsd %xmm0, OFF_R_UR0(%rbp)

    movsd OFF_R_SR(%rbp), %xmm0
    subsd OFF_R_UR(%rbp), %xmm0
    movsd OFF_R_UR0(%rbp), %xmm1
    mulsd %xmm0, %xmm1

    movsd OFF_R_SL(%rbp), %xmm2
    subsd OFF_R_UL(%rbp), %xmm2
    movsd OFF_R_UL0(%rbp), %xmm3
    mulsd %xmm2, %xmm3

    subsd %xmm3, %xmm1
    addsd OFF_R_PL(%rbp), %xmm1
    subsd OFF_R_PR(%rbp), %xmm1

    movsd OFF_R_SR(%rbp), %xmm4
    subsd OFF_R_UR(%rbp), %xmm4
    mulsd OFF_R_RHOR(%rbp), %xmm4

    movsd OFF_R_SL(%rbp), %xmm5
    subsd OFF_R_UL(%rbp), %xmm5
    mulsd OFF_R_RHOL(%rbp), %xmm5

    subsd %xmm5, %xmm4
    divsd %xmm4, %xmm1
    movsd %xmm1, OFF_R_QSTAR(%rbp)

    movsd OFF_R_SL(%rbp), %xmm0
    subsd OFF_R_UL(%rbp), %xmm0
    movsd OFF_R_QSTAR(%rbp), %xmm2
    subsd OFF_R_UL(%rbp), %xmm2
    mulsd %xmm2, %xmm0
    mulsd OFF_R_RHOL(%rbp), %xmm0
    addsd OFF_R_PL(%rbp), %xmm0
    movsd %xmm0, OFF_R_PSTAR(%rbp)

    movsd OFF_R_UL0(%rbp), %xmm0
    movsd %xmm0, OFF_R_FL0(%rbp)
    movsd %xmm0, %xmm1
    mulsd OFF_R_UL(%rbp), %xmm1
    addsd OFF_R_PL(%rbp), %xmm1
    movsd %xmm1, OFF_R_FL1(%rbp)
    movsd %xmm0, %xmm2
    mulsd OFF_R_VL(%rbp), %xmm2
    movsd %xmm2, OFF_R_FL2(%rbp)
    movsd %xmm0, %xmm3
    mulsd OFF_R_WL(%rbp), %xmm3
    movsd %xmm3, OFF_R_FL3(%rbp)
    movsd OFF_R_EL(%rbp), %xmm4
    addsd OFF_R_PL(%rbp), %xmm4
    mulsd OFF_R_UL(%rbp), %xmm4
    movsd %xmm4, OFF_R_FL4(%rbp)

    movsd OFF_R_UR0(%rbp), %xmm0
    movsd %xmm0, OFF_R_FR0(%rbp)
    movsd %xmm0, %xmm1
    mulsd OFF_R_UR(%rbp), %xmm1
    addsd OFF_R_PR(%rbp), %xmm1
    movsd %xmm1, OFF_R_FR1(%rbp)
    movsd %xmm0, %xmm2
    mulsd OFF_R_VR(%rbp), %xmm2
    movsd %xmm2, OFF_R_FR2(%rbp)
    movsd %xmm0, %xmm3
    mulsd OFF_R_WR(%rbp), %xmm3
    movsd %xmm3, OFF_R_FR3(%rbp)
    movsd OFF_R_ER(%rbp), %xmm4
    addsd OFF_R_PR(%rbp), %xmm4
    mulsd OFF_R_UR(%rbp), %xmm4
    movsd %xmm4, OFF_R_FR4(%rbp)

    movsd OFF_R_SL(%rbp), %xmm0
    subsd OFF_R_UL(%rbp), %xmm0
    movsd %xmm0, OFF_R_NL(%rbp)
    movsd OFF_R_SL(%rbp), %xmm1
    subsd OFF_R_QSTAR(%rbp), %xmm1
    movsd %xmm1, OFF_R_DL(%rbp)

    movsd OFF_R_SR(%rbp), %xmm0
    subsd OFF_R_UR(%rbp), %xmm0
    movsd %xmm0, OFF_R_NR(%rbp)
    movsd OFF_R_SR(%rbp), %xmm1
    subsd OFF_R_QSTAR(%rbp), %xmm1
    movsd %xmm1, OFF_R_DR(%rbp)

    movsd OFF_R_RHOL(%rbp), %xmm0
    mulsd OFF_R_NL(%rbp), %xmm0
    divsd OFF_R_DL(%rbp), %xmm0
    movsd %xmm0, OFF_R_RSL(%rbp)

    movsd %xmm0, %xmm1
    mulsd OFF_R_QSTAR(%rbp), %xmm1
    movsd %xmm1, OFF_R_MSL(%rbp)

    movsd %xmm0, %xmm2
    mulsd OFF_R_VL(%rbp), %xmm2
    movsd %xmm2, OFF_R_VSL(%rbp)

    movsd %xmm0, %xmm3
    mulsd OFF_R_WL(%rbp), %xmm3
    movsd %xmm3, OFF_R_WSL(%rbp)

    movsd OFF_R_EL(%rbp), %xmm4
    mulsd OFF_R_NL(%rbp), %xmm4
    movsd OFF_R_PSTAR(%rbp), %xmm5
    mulsd OFF_R_QSTAR(%rbp), %xmm5
    addsd %xmm5, %xmm4
    movsd OFF_R_PL(%rbp), %xmm6
    mulsd OFF_R_UL(%rbp), %xmm6
    subsd %xmm6, %xmm4
    divsd OFF_R_DL(%rbp), %xmm4
    movsd %xmm4, OFF_R_ESL(%rbp)

    movsd OFF_R_RHOR(%rbp), %xmm0
    mulsd OFF_R_NR(%rbp), %xmm0
    divsd OFF_R_DR(%rbp), %xmm0
    movsd %xmm0, OFF_R_RSR(%rbp)

    movsd %xmm0, %xmm1
    mulsd OFF_R_QSTAR(%rbp), %xmm1
    movsd %xmm1, OFF_R_MSR(%rbp)

    movsd %xmm0, %xmm2
    mulsd OFF_R_VR(%rbp), %xmm2
    movsd %xmm2, OFF_R_VSR(%rbp)

    movsd %xmm0, %xmm3
    mulsd OFF_R_WR(%rbp), %xmm3
    movsd %xmm3, OFF_R_WSR(%rbp)

    movsd OFF_R_ER(%rbp), %xmm4
    mulsd OFF_R_NR(%rbp), %xmm4
    movsd OFF_R_PSTAR(%rbp), %xmm5
    mulsd OFF_R_QSTAR(%rbp), %xmm5
    addsd %xmm5, %xmm4
    movsd OFF_R_PR(%rbp), %xmm6
    mulsd OFF_R_UR(%rbp), %xmm6
    subsd %xmm6, %xmm4
    divsd OFF_R_DR(%rbp), %xmm4
    movsd %xmm4, OFF_R_ESR(%rbp)

    xorpd %xmm15, %xmm15
    mov OFF_HYBRID(%rbp), %eax
    mov OFF_H(%rbp), %r11d
    cmp $0, %eax
    je .rf_normal
    cmp $0, %r11d
    je .rf_normal

    movsd OFF_R_SL(%rbp), %xmm1
    comisd %xmm15, %xmm1
    ja .rf_sel_FL
    movsd OFF_R_SR(%rbp), %xmm2
    comisd %xmm15, %xmm2
    jb .rf_sel_FR
    jmp .rf_sel_hlle

.rf_normal:
    movsd OFF_R_SL(%rbp), %xmm1
    comisd %xmm15, %xmm1
    jae .rf_sel_FL
    movsd OFF_R_QSTAR(%rbp), %xmm2
    comisd %xmm15, %xmm2
    jae .rf_sel_starL
    movsd OFF_R_SR(%rbp), %xmm3
    comisd %xmm15, %xmm3
    jae .rf_sel_starR
    jmp .rf_sel_FR

.rf_sel_FL:
    movsd OFF_R_FL0(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+0(%rbp)
    movsd OFF_R_FL1(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+8(%rbp)
    movsd OFF_R_FL2(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+16(%rbp)
    movsd OFF_R_FL3(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+24(%rbp)
    movsd OFF_R_FL4(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+32(%rbp)
    ret

.rf_sel_FR:
    movsd OFF_R_FR0(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+0(%rbp)
    movsd OFF_R_FR1(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+8(%rbp)
    movsd OFF_R_FR2(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+16(%rbp)
    movsd OFF_R_FR3(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+24(%rbp)
    movsd OFF_R_FR4(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+32(%rbp)
    ret

.rf_sel_starL:
    movsd OFF_R_RSL(%rbp), %xmm0
    subsd OFF_R_RHOL(%rbp), %xmm0
    mulsd OFF_R_SL(%rbp), %xmm0
    addsd OFF_R_FL0(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+0(%rbp)

    movsd OFF_R_MSL(%rbp), %xmm0
    subsd OFF_R_UL0(%rbp), %xmm0
    mulsd OFF_R_SL(%rbp), %xmm0
    addsd OFF_R_FL1(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+8(%rbp)

    movsd OFF_R_RHOL(%rbp), %xmm0
    mulsd OFF_R_VL(%rbp), %xmm0
    movsd OFF_R_VSL(%rbp), %xmm1
    subsd %xmm0, %xmm1
    mulsd OFF_R_SL(%rbp), %xmm1
    addsd OFF_R_FL2(%rbp), %xmm1
    movsd %xmm1, OFF_FRESULT+16(%rbp)

    movsd OFF_R_RHOL(%rbp), %xmm0
    mulsd OFF_R_WL(%rbp), %xmm0
    movsd OFF_R_WSL(%rbp), %xmm1
    subsd %xmm0, %xmm1
    mulsd OFF_R_SL(%rbp), %xmm1
    addsd OFF_R_FL3(%rbp), %xmm1
    movsd %xmm1, OFF_FRESULT+24(%rbp)

    movsd OFF_R_ESL(%rbp), %xmm0
    subsd OFF_R_EL(%rbp), %xmm0
    mulsd OFF_R_SL(%rbp), %xmm0
    addsd OFF_R_FL4(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+32(%rbp)
    ret

.rf_sel_starR:
    movsd OFF_R_RSR(%rbp), %xmm0
    subsd OFF_R_RHOR(%rbp), %xmm0
    mulsd OFF_R_SR(%rbp), %xmm0
    addsd OFF_R_FR0(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+0(%rbp)

    movsd OFF_R_MSR(%rbp), %xmm0
    subsd OFF_R_UR0(%rbp), %xmm0
    mulsd OFF_R_SR(%rbp), %xmm0
    addsd OFF_R_FR1(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+8(%rbp)

    movsd OFF_R_RHOR(%rbp), %xmm0
    mulsd OFF_R_VR(%rbp), %xmm0
    movsd OFF_R_VSR(%rbp), %xmm1
    subsd %xmm0, %xmm1
    mulsd OFF_R_SR(%rbp), %xmm1
    addsd OFF_R_FR2(%rbp), %xmm1
    movsd %xmm1, OFF_FRESULT+16(%rbp)

    movsd OFF_R_RHOR(%rbp), %xmm0
    mulsd OFF_R_WR(%rbp), %xmm0
    movsd OFF_R_WSR(%rbp), %xmm1
    subsd %xmm0, %xmm1
    mulsd OFF_R_SR(%rbp), %xmm1
    addsd OFF_R_FR3(%rbp), %xmm1
    movsd %xmm1, OFF_FRESULT+24(%rbp)

    movsd OFF_R_ESR(%rbp), %xmm0
    subsd OFF_R_ER(%rbp), %xmm0
    mulsd OFF_R_SR(%rbp), %xmm0
    addsd OFF_R_FR4(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+32(%rbp)
    ret

.rf_sel_hlle:
    movsd OFF_R_SR(%rbp), %xmm7
    subsd OFF_R_SL(%rbp), %xmm7
    movsd %xmm7, OFF_X_FC(%rbp)

    movsd OFF_R_SR(%rbp), %xmm6
    mulsd OFF_R_SL(%rbp), %xmm6

    movsd OFF_R_SR(%rbp), %xmm0
    mulsd OFF_R_FL0(%rbp), %xmm0
    movsd OFF_R_SL(%rbp), %xmm1
    mulsd OFF_R_FR0(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd OFF_R_RHOR(%rbp), %xmm2
    subsd OFF_R_RHOL(%rbp), %xmm2
    mulsd %xmm6, %xmm2
    addsd %xmm2, %xmm0
    divsd OFF_X_FC(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+0(%rbp)

    movsd OFF_R_SR(%rbp), %xmm0
    mulsd OFF_R_FL1(%rbp), %xmm0
    movsd OFF_R_SL(%rbp), %xmm1
    mulsd OFF_R_FR1(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd OFF_R_UR0(%rbp), %xmm2
    subsd OFF_R_UL0(%rbp), %xmm2
    mulsd %xmm6, %xmm2
    addsd %xmm2, %xmm0
    divsd OFF_X_FC(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+8(%rbp)

    movsd OFF_R_SR(%rbp), %xmm0
    mulsd OFF_R_FL2(%rbp), %xmm0
    movsd OFF_R_SL(%rbp), %xmm1
    mulsd OFF_R_FR2(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd OFF_R_RHOR(%rbp), %xmm2
    mulsd OFF_R_VR(%rbp), %xmm2
    movsd OFF_R_RHOL(%rbp), %xmm3
    mulsd OFF_R_VL(%rbp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm6, %xmm2
    addsd %xmm2, %xmm0
    divsd OFF_X_FC(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+16(%rbp)

    movsd OFF_R_SR(%rbp), %xmm0
    mulsd OFF_R_FL3(%rbp), %xmm0
    movsd OFF_R_SL(%rbp), %xmm1
    mulsd OFF_R_FR3(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd OFF_R_RHOR(%rbp), %xmm2
    mulsd OFF_R_WR(%rbp), %xmm2
    movsd OFF_R_RHOL(%rbp), %xmm3
    mulsd OFF_R_WL(%rbp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm6, %xmm2
    addsd %xmm2, %xmm0
    divsd OFF_X_FC(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+24(%rbp)

    movsd OFF_R_SR(%rbp), %xmm0
    mulsd OFF_R_FL4(%rbp), %xmm0
    movsd OFF_R_SL(%rbp), %xmm1
    mulsd OFF_R_FR4(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd OFF_R_ER(%rbp), %xmm2
    subsd OFF_R_EL(%rbp), %xmm2
    mulsd %xmm6, %xmm2
    addsd %xmm2, %xmm0
    divsd OFF_X_FC(%rbp), %xmm0
    movsd %xmm0, OFF_FRESULT+32(%rbp)
    ret

.rf_zero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, OFF_FRESULT+0(%rbp)
    movsd %xmm0, OFF_FRESULT+8(%rbp)
    movsd %xmm0, OFF_FRESULT+16(%rbp)
    movsd %xmm0, OFF_FRESULT+24(%rbp)
    movsd %xmm0, OFF_FRESULT+32(%rbp)
    ret

.size ni_faceflux, .-ni_faceflux

.section .rodata
.align 8
half_const:   .double 0.5
one_const:    .double 1.0
eta_const:    .double 1e-99
c085:         .double 0.85
c075:         .double 0.75
inv010:       .double 10.0
inv050:       .double 2.0
c1_3:         .double 0.333333333333333333
c7_6:         .double 1.16666666666666667
c11_6:        .double 1.83333333333333333
cneg1_6:      .double -0.166666666666666667
c5_6:         .double 0.833333333333333333
c13_12:       .double 1.08333333333333333
c1_4:         .double 0.25
c4_0:         .double 4.0
c3_0:         .double 3.0
eps36:        .double 1e-36
gp1: .double 0.1
gp2: .double 0.6
gp3: .double 0.3
gm1: .double 0.3
gm2: .double 0.6
gm3: .double 0.1
