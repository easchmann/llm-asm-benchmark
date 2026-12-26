/* call-id: 136901 */
.text
.globl ni_faceflux
.type ni_faceflux,@function

/*
void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
                  double tiny, double smalldens, double smallpres,
                  double cvisc, double *flux)

SysV AMD64:
 rdi = n
 rsi = q
 rdx = shock
 rcx = hybrid
 xmm0 = tiny
 xmm1 = smalldens
 xmm2 = smallpres
 xmm3 = cvisc
 r8  = flux
*/

.set QSTRIDE, 56   /* 7 doubles per cell */

/* Frame layout (all offsets from rbp, fixed, no dynamic rsp changes except the
   initial sub). We avoid "local calls" that need complex stack bookkeeping by
   inlining everything with plain stack slots computed from rbp. */

/*
 rbp-8    : n
 rbp-16   : q
 rbp-24   : shock
 rbp-32   : hybrid
 rbp-40   : tiny
 rbp-48   : smalldens
 rbp-56   : smallpres
 rbp-64   : cvisc
 rbp-72   : flux
 rbp-80   : f (current face index)
 rbp-88   : H flag (long, 0/1)

 Scratch for per-face variables (7 vars for both plus and minus reconstruction):
 rbp-200 .. rbp-200+56   : Qp_A[0..6] (8 bytes each) -> rbp-200 - 8*v
 we just use a big scratch block starting at rbp-800 downward, 1024 bytes reserved.
*/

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

/* Qp_A and Qm_B: 7 doubles each */
.set OFF_QPA,       -160   /* -160 .. -160-48 = -208, i.e. -160-8*v */
.set OFF_QMB,       -240   /* -240-8*v */

/* V_L, V_R working copies (7 doubles each) after clamping */
.set OFF_VL,        -320
.set OFF_VR,        -400

/* Riemann flux result (5 doubles) */
.set OFF_FRESULT,   -440

/* nu, W_A(5), W_B(5) */
.set OFF_NU,        -448
.set OFF_WA,        -512
.set OFF_WB,         -576

/* ---- riemann scratch (big block) ---- */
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

.set OFF_R_RSL,  -888   /* rho*_L */
.set OFF_R_MSL,  -896   /* mom_x*_L */
.set OFF_R_VSL,  -904   /* mom_y*_L */
.set OFF_R_WSL,  -912   /* mom_z*_L */
.set OFF_R_ESL,  -920   /* E*_L */

.set OFF_R_RSR,  -928
.set OFF_R_MSR,  -936
.set OFF_R_VSR,  -944
.set OFF_R_WSR,  -952
.set OFF_R_ESR,  -960

.set OFF_R_UL0,  -968   /* rho_L*u_L cached */
.set OFF_R_UR0,  -976   /* rho_R*u_R cached */

/* Reconstruction scratch (reused per variable) */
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

/* store fC for cell A and cell B */
.set OFF_FCA,    -1136
.set OFF_FCB,    -1144

.set FRAME_SIZE, 1200

ni_faceflux:
    push rbp
    mov rbp, rsp
    sub rsp, FRAME_SIZE
    and rsp, -32

    mov [rbp+OFF_N], rdi
    mov [rbp+OFF_Q], rsi
    mov [rbp+OFF_SHOCK], rdx
    mov [rbp+OFF_HYBRID], rcx
    movsd [rbp+OFF_TINY], xmm0
    movsd [rbp+OFF_SMALLDENS], xmm1
    movsd [rbp+OFF_SMALLPRES], xmm2
    movsd [rbp+OFF_CVISC], xmm3
    mov [rbp+OFF_FLUX], r8

    mov qword [rbp+OFF_F], 0
.face_loop:
    mov rax, [rbp+OFF_F]
    cmp rax, [rbp+OFF_N]
    jg .face_loop_end

    /* cell A = f-1, cell B = f */
    /* compute fC for A and B */
    mov rdi, rax
    dec rdi
    call compute_fC
    movsd [rbp+OFF_FCA], xmm0

    mov rdi, rax
    call compute_fC
    movsd [rbp+OFF_FCB], xmm0

    /* reconstruct 7 variables */
    mov r14, 0
.recon_loop:
    cmp r14, 7
    jge .recon_done

    mov rax, [rbp+OFF_F]
    dec rax
    mov rdi, rax          /* cell A */
    mov rsi, r14
    movsd xmm0, [rbp+OFF_FCA]
    call compute_Qp
    mov rax, OFF_QPA
    sub rax, r14, 8
    /* OFF_QPA - 8*v */
    mov rcx, r14
    imul rcx, 8
    mov rax, OFF_QPA
    sub rax, rcx
    movsd [rbp+rax], xmm0

    mov rax, [rbp+OFF_F]
    mov rdi, rax           /* cell B */
    mov rsi, r14
    movsd xmm0, [rbp+OFF_FCB]
    call compute_Qm
    mov rcx, r14
    imul rcx, 8
    mov rax, OFF_QMB
    sub rax, rcx
    movsd [rbp+rax], xmm0

    inc r14
    jmp .recon_loop
.recon_done:

    /* limiter: for each var, if (Qp-q0)*(q0-Qm) <= 0 both -> q0.
       Note: Qp uses q0 of cell A, Qm uses q0 of cell B -- these are DIFFERENT
       cells' center value in general (A != B). Per problem statement the
       limiter pairs Q+_C and Q-_C of the SAME cell C. Here V_L = Q+_A and
       V_R = Q-_B refer to different cells, so no cross limiter applies at
       the face. The limiter was already applied when Q+_A and Q-_A (same
       cell) were computed -- but we only need Q+_A and Q-_B here, not Q-_A
       or Q+_B. So apply limiter per-cell using both Q+ and Q- of that same
       cell for correctness. */

    /* Recompute properly: for cell A we need Q+_A (used) and Q-_A (for limiter).
       For cell B we need Q-_B (used) and Q+_B (for limiter). */
    mov r14, 0
.limiter_loop:
    cmp r14, 7
    jge .limiter_done

    /* cell A: compute Q-_A too, apply limiter with Q+_A */
    mov rax, [rbp+OFF_F]
    dec rax
    mov rdi, rax
    mov rsi, r14
    movsd xmm0, [rbp+OFF_FCA]
    call compute_Qm
    /* xmm0 = Q-_A */
    mov rcx, r14
    imul rcx, 8
    mov rax, OFF_QPA
    sub rax, rcx
    movsd xmm1, [rbp+rax]   /* Q+_A */
    /* q0 of cell A */
    mov rax, [rbp+OFF_F]
    dec rax
    call get_q0
    /* xmm2 = q0 */
    movsd xmm3, xmm1
    subsd xmm3, xmm2        /* Qp - q0 */
    movsd xmm4, xmm2
    subsd xmm4, xmm0        /* q0 - Qm */
    mulsd xmm3, xmm4
    xorpd xmm5, xmm5
    comisd xmm3, xmm5
    ja .limiter_A_keep
    movsd xmm1, xmm2
.limiter_A_keep:
    mov rcx, r14
    imul rcx, 8
    mov rax, OFF_QPA
    sub rax, rcx
    movsd [rbp+rax], xmm1

    /* cell B: compute Q+_B too, apply limiter with Q-_B */
    mov rax, [rbp+OFF_F]
    mov rdi, rax
    mov rsi, r14
    movsd xmm0, [rbp+OFF_FCB]
    call compute_Qp
    /* xmm0 = Q+_B */
    mov rcx, r14
    imul rcx, 8
    mov rax, OFF_QMB
    sub rax, rcx
    movsd xmm1, [rbp+rax]   /* Q-_B */
    mov rax, [rbp+OFF_F]
    call get_q0
    /* xmm2 = q0 of B */
    movsd xmm3, xmm0
    subsd xmm3, xmm2
    movsd xmm4, xmm2
    subsd xmm4, xmm1
    mulsd xmm3, xmm4
    xorpd xmm5, xmm5
    comisd xmm3, xmm5
    ja .limiter_B_keep
    movsd xmm1, xmm2
.limiter_B_keep:
    mov rcx, r14
    imul rcx, 8
    mov rax, OFF_QMB
    sub rax, rcx
    movsd [rbp+rax], xmm1

    inc r14
    jmp .limiter_loop
.limiter_done:

    /* Copy Qp_A -> V_L, Qm_B -> V_R */
    mov r14, 0
.copy_loop:
    cmp r14, 7
    jge .copy_done
    mov rcx, r14
    imul rcx, 8
    mov rax, OFF_QPA
    sub rax, rcx
    movsd xmm0, [rbp+rax]
    mov rax, OFF_VL
    sub rax, rcx
    movsd [rbp+rax], xmm0

    mov rax, OFF_QMB
    sub rax, rcx
    movsd xmm0, [rbp+rax]
    mov rax, OFF_VR
    sub rax, rcx
    movsd [rbp+rax], xmm0
    inc r14
    jmp .copy_loop
.copy_done:

    /* clamp rho, p for V_L and V_R */
    movsd xmm0, [rbp+OFF_VL]        /* rho_L (var0) */
    movsd xmm1, [rbp+OFF_SMALLDENS]
    maxsd xmm0, xmm1
    movsd [rbp+OFF_VL], xmm0
    mov rcx, 4
    imul rcx, 8
    mov rax, OFF_VL
    sub rax, rcx
    movsd xmm0, [rbp+rax]
    movsd xmm1, [rbp+OFF_SMALLPRES]
    maxsd xmm0, xmm1
    movsd [rbp+rax], xmm0

    movsd xmm0, [rbp+OFF_VR]
    movsd xmm1, [rbp+OFF_SMALLDENS]
    maxsd xmm0, xmm1
    movsd [rbp+OFF_VR], xmm0
    mov rcx, 4
    imul rcx, 8
    mov rax, OFF_VR
    sub rax, rcx
    movsd xmm0, [rbp+rax]
    movsd xmm1, [rbp+OFF_SMALLPRES]
    maxsd xmm0, xmm1
    movsd [rbp+rax], xmm0

    /* H flag: shock[(f-1)+1] != 0 or shock[f+1] != 0, i.e shock[f] or shock[f+1] */
    mov rdx, [rbp+OFF_SHOCK]
    mov rax, [rbp+OFF_F]
    mov ecx, [rdx + rax*4]
    mov rax, [rbp+OFF_F]
    inc rax
    mov r9d, [rdx + rax*4]
    or ecx, r9d
    mov [rbp+OFF_H], ecx

    /* call riemann solver */
    lea rdi, [rbp+OFF_VL]
    lea rsi, [rbp+OFF_VR]
    call riemann_flux
    /* result in xmm0..xmm4 via stack OFF_FRESULT, stored by riemann_flux */

    /* Artificial viscosity using unreconstructed cells A,B raw q data */
    mov rsi, [rbp+OFF_Q]
    mov rax, [rbp+OFF_F]
    dec rax
    add rax, 3
    imul rax, QSTRIDE
    lea r8, [rsi+rax]     /* ptr cell A */
    mov rax, [rbp+OFF_F]
    add rax, 3
    imul rax, QSTRIDE
    lea r9, [rsi+rax]     /* ptr cell B */

    movsd xmm0, [r8+1*8]
    movsd xmm1, [r9+1*8]
    subsd xmm0, xmm1
    xorpd xmm2, xmm2
    maxsd xmm0, xmm2
    movsd xmm1, [rbp+OFF_CVISC]
    mulsd xmm0, xmm1
    movsd [rbp+OFF_NU], xmm0

    lea rdi, [rbp+OFF_WA]
    mov rsi, r8
    call compute_W
    lea rdi, [rbp+OFF_WB]
    mov rsi, r9
    call compute_W

    mov r10, [rbp+OFF_FLUX]
    mov rax, [rbp+OFF_F]
    imul rax, 5
    lea r10, [r10 + rax*8]

    mov rcx, 0
.visc_loop:
    cmp rcx, 5
    jge .visc_done
    mov rax, rcx
    imul rax, 8
    mov r11, OFF_FRESULT
    add r11, rax
    movsd xmm0, [rbp+r11]
    mov r11, OFF_WA
    add r11, rax
    movsd xmm1, [rbp+r11]
    mov r11, OFF_WB
    add r11, rax
    movsd xmm2, [rbp+r11]
    subsd xmm1, xmm2
    movsd xmm3, [rbp+OFF_NU]
    mulsd xmm1, xmm3
    addsd xmm0, xmm1
    movsd [r10 + rcx*8], xmm0
    inc rcx
    jmp .visc_loop
.visc_done:

    mov rax, [rbp+OFF_F]
    inc rax
    mov [rbp+OFF_F], rax
    jmp .face_loop
.face_loop_end:

    mov rsp, rbp
    pop rbp
    ret

/* ======================================================================
   get_q0: rdi = cell index C. Returns xmm2 = q[7*(C+3)+ r14_saved?] -- NO,
   this helper needs variable index too. We pass it via a global temp since
   r14 holds the variable index at call sites above.
   rdi = C, r14 = variable index (preserved by caller convention: callee must
   not clobber r14, which we honor).
   ====================================================================== */
get_q0:
    mov rsi, [rbp+OFF_Q]
    mov rax, rdi
    add rax, 3
    imul rax, QSTRIDE
    lea rax, [rsi+rax]
    movsd xmm2, [rax + r14*8]
    ret

/* ======================================================================
   compute_W: rdi = dest ptr (5 doubles, via [rbp+offset] style not used here;
   rdi is an absolute address), rsi = ptr to cell raw data (7 doubles)
   dest = (rho, rho*u, rho*v, rho*w, Ev)
   ====================================================================== */
compute_W:
    movsd xmm0, [rsi+0*8]
    movsd xmm1, [rsi+1*8]
    movsd xmm2, [rsi+2*8]
    movsd xmm3, [rsi+3*8]
    movsd xmm4, [rsi+6*8]

    movsd [rdi+0*8], xmm0
    movsd xmm5, xmm0
    mulsd xmm5, xmm1
    movsd [rdi+1*8], xmm5
    movsd xmm5, xmm0
    mulsd xmm5, xmm2
    movsd [rdi+2*8], xmm5
    movsd xmm5, xmm0
    mulsd xmm5, xmm3
    movsd [rdi+3*8], xmm5

    movsd xmm6, xmm1
    mulsd xmm6, xmm1
    movsd xmm7, xmm2
    mulsd xmm7, xmm2
    addsd xmm6, xmm7
    movsd xmm7, xmm3
    mulsd xmm7, xmm3
    addsd xmm6, xmm7
    mulsd xmm6, xmm0
    mulsd xmm6, QWORD PTR half_const[rip]
    addsd xmm6, xmm4
    movsd [rdi+4*8], xmm6
    ret

/* ======================================================================
   compute_fC: rdi = cell index C. Returns xmm0 = f_C.
   Uses q pointer from [rbp+OFF_Q].
   ====================================================================== */
compute_fC:
    mov rsi, [rbp+OFF_Q]
    mov rax, rdi
    add rax, 3
    imul rax, QSTRIDE
    lea r9, [rsi+rax]

    mov rax, rdi
    add rax, 1
    add rax, 3
    imul rax, QSTRIDE
    lea r10, [rsi+rax]

    mov rax, rdi
    sub rax, 1
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [rsi+rax]

    mov rax, rdi
    add rax, 2
    add rax, 3
    imul rax, QSTRIDE
    lea rbx, [rsi+rax]

    mov rax, rdi
    sub rax, 2
    add rax, 3
    imul rax, QSTRIDE
    lea r8, [rsi+rax]

    movsd xmm0, [r10+4*8]
    movsd xmm1, [r11+4*8]
    subsd xmm0, xmm1
    movsd xmm2, xmm0
    xorpd xmm3, xmm3
    subsd xmm3, xmm2
    maxsd xmm0, xmm3

    movsd xmm1, [rbx+4*8]
    movsd xmm2, [r8+4*8]
    subsd xmm1, xmm2
    movsd xmm3, xmm1
    xorpd xmm4, xmm4
    subsd xmm4, xmm3
    maxsd xmm1, xmm4
    movsd xmm2, QWORD PTR eta_const[rip]
    maxsd xmm1, xmm2

    movsd xmm5, xmm0
    divsd xmm5, xmm1

    movsd xmm6, [r9+5*8]
    movsd xmm7, [r9+4*8]
    mulsd xmm6, xmm7
    movsd xmm8, xmm0
    divsd xmm8, xmm6

    movsd xmm9, QWORD PTR c085[rip]
    subsd xmm9, xmm5
    mulsd xmm9, QWORD PTR inv010[rip]
    xorpd xmm10, xmm10
    maxsd xmm9, xmm10
    movsd xmm10, QWORD PTR one_const[rip]
    minsd xmm9, xmm10

    movsd xmm11, QWORD PTR c075[rip]
    subsd xmm11, xmm8
    mulsd xmm11, QWORD PTR inv050[rip]
    xorpd xmm12, xmm12
    maxsd xmm11, xmm12
    movsd xmm12, QWORD PTR one_const[rip]
    minsd xmm11, xmm12

    movsd xmm13, xmm9
    maxsd xmm13, xmm11

    movsd xmm14, [r10+1*8]
    movsd xmm15, [r9+1*8]
    comisd xmm14, xmm15
    jb .fc_use_candidate
    movsd xmm0, QWORD PTR one_const[rip]
    ret
.fc_use_candidate:
    movsd xmm0, xmm13
    ret

/* ======================================================================
   compute_Qp: rdi = cell C index, rsi = variable index, xmm0 = f_C.
   Returns xmm0 = Q+_C for variable rsi (before cross-cell limiter).
   Must NOT clobber r14 (caller's loop variable) if rsi aliases r14's value --
   we only read rsi, never write r14, so it's fine; but rsi itself may equal
   r14 register contents copied in, no issue since we don't touch r14 reg.
   ====================================================================== */
compute_Qp:
    movsd [rbp+OFF_X_FC], xmm0
    mov r8, [rbp+OFF_Q]
    mov r9, rdi
    mov r10, rsi

    mov rax, r9
    sub rax, 2
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm1, [r11 + r10*8]
    movsd [rbp+OFF_X_QM2], xmm1

    mov rax, r9
    sub rax, 1
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm2, [r11 + r10*8]
    movsd [rbp+OFF_X_QM1], xmm2

    mov rax, r9
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm3, [r11 + r10*8]
    movsd [rbp+OFF_X_Q0], xmm3

    mov rax, r9
    add rax, 1
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm4, [r11 + r10*8]
    movsd [rbp+OFF_X_QP1], xmm4

    mov rax, r9
    add rax, 2
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm5, [r11 + r10*8]
    movsd [rbp+OFF_X_QP2], xmm5

    /* P1 = 1/3 qm2 - 7/6 qm1 + 11/6 q0 */
    movsd xmm6, xmm1
    mulsd xmm6, QWORD PTR c1_3[rip]
    movsd xmm7, xmm2
    mulsd xmm7, QWORD PTR c7_6[rip]
    subsd xmm6, xmm7
    movsd xmm7, xmm3
    mulsd xmm7, QWORD PTR c11_6[rip]
    addsd xmm6, xmm7
    movsd [rbp+OFF_X_P1], xmm6

    /* P2 = -1/6 qm1 + 5/6 q0 + 1/3 qp1 */
    movsd xmm6, xmm2
    mulsd xmm6, QWORD PTR cneg1_6[rip]
    movsd xmm7, xmm3
    mulsd xmm7, QWORD PTR c5_6[rip]
    addsd xmm6, xmm7
    movsd xmm7, xmm4
    mulsd xmm7, QWORD PTR c1_3[rip]
    addsd xmm6, xmm7
    movsd [rbp+OFF_X_P2], xmm6

    /* P3 = 1/3 q0 + 5/6 qp1 - 1/6 qp2 */
    movsd xmm6, xmm3
    mulsd xmm6, QWORD PTR c1_3[rip]
    movsd xmm7, xmm4
    mulsd xmm7, QWORD PTR c5_6[rip]
    addsd xmm6, xmm7
    movsd xmm7, xmm5
    mulsd xmm7, QWORD PTR cneg1_6[rip]
    addsd xmm6, xmm7
    movsd [rbp+OFF_X_P3], xmm6

    /* beta1 = 13/12*(qm2-2qm1+q0)^2 + 1/4*(qm2-4qm1+3q0)^2 */
    movsd xmm6, xmm1
    subsd xmm6, xmm2
    subsd xmm6, xmm2
    addsd xmm6, xmm3
    mulsd xmm6, xmm6
    mulsd xmm6, QWORD PTR c13_12[rip]
    movsd xmm7, xmm1
    movsd xmm8, xmm2
    mulsd xmm8, QWORD PTR c4_0[rip]
    subsd xmm7, xmm8
    movsd xmm8, xmm3
    mulsd xmm8, QWORD PTR c3_0[rip]
    addsd xmm7, xmm8
    mulsd xmm7, xmm7
    mulsd xmm7, QWORD PTR c1_4[rip]
    addsd xmm6, xmm7
    movsd [rbp+OFF_X_B1], xmm6

    /* beta2 = 13/12*(qm1-2q0+qp1)^2 + 1/4*(qm1-qp1)^2 */
    movsd xmm6, xmm2
    subsd xmm6, xmm3
    subsd xmm6, xmm3
    addsd xmm6, xmm4
    mulsd xmm6, xmm6
    mulsd xmm6, QWORD PTR c13_12[rip]
    movsd xmm7, xmm2
    subsd xmm7, xmm4
    mulsd xmm7, xmm7
    mulsd xmm7, QWORD PTR c1_4[rip]
    addsd xmm6, xmm7
    movsd [rbp+OFF_X_B2], xmm6

    /* beta3 = 13/12*(q0-2qp1+qp2)^2 + 1/4*(3q0-4qp1+qp2)^2 */
    movsd xmm6, xmm3
    subsd xmm6, xmm4
    subsd xmm6, xmm4
    addsd xmm6, xmm5
    mulsd xmm6, xmm6
    mulsd xmm6, QWORD PTR c13_12[rip]
    movsd xmm7, xmm3
    mulsd xmm7, QWORD PTR c3_0[rip]
    movsd xmm8, xmm4
    mulsd xmm8, QWORD PTR c4_0[rip]
    subsd xmm7, xmm8
    addsd xmm7, xmm5
    mulsd xmm7, xmm7
    mulsd xmm7, QWORD PTR c1_4[rip]
    addsd xmm6, xmm7
    movsd [rbp+OFF_X_B3], xmm6

    /* tau5 = |beta1 - beta3| */
    movsd xmm0, [rbp+OFF_X_B1]
    movsd xmm1, [rbp+OFF_X_B3]
    subsd xmm0, xmm1
    movsd xmm2, xmm0
    xorpd xmm3, xmm3
    subsd xmm3, xmm2
    maxsd xmm0, xmm3
    movsd [rbp+OFF_X_TAU], xmm0

    /* alpha_k = g_k*(1+tau5/(beta_k+eps36)), g = (0.1,0.6,0.3) */
    movsd xmm1, [rbp+OFF_X_B1]
    addsd xmm1, QWORD PTR eps36[rip]
    movsd xmm2, [rbp+OFF_X_TAU]
    divsd xmm2, xmm1
    addsd xmm2, QWORD PTR one_const[rip]
    mulsd xmm2, QWORD PTR gp1[rip]
    movsd [rbp+OFF_X_A1], xmm2

    movsd xmm1, [rbp+OFF_X_B2]
    addsd xmm1, QWORD PTR eps36[rip]
    movsd xmm2, [rbp+OFF_X_TAU]
    divsd xmm2, xmm1
    addsd xmm2, QWORD PTR one_const[rip]
    mulsd xmm2, QWORD PTR gp2[rip]
    movsd [rbp+OFF_X_A2], xmm2

    movsd xmm1, [rbp+OFF_X_B3]
    addsd xmm1, QWORD PTR eps36[rip]
    movsd xmm2, [rbp+OFF_X_TAU]
    divsd xmm2, xmm1
    addsd xmm2, QWORD PTR one_const[rip]
    mulsd xmm2, QWORD PTR gp3[rip]
    movsd [rbp+OFF_X_A3], xmm2

    movsd xmm0, [rbp+OFF_X_A1]
    addsd xmm0, [rbp+OFF_X_A2]
    addsd xmm0, [rbp+OFF_X_A3]
    movsd [rbp+OFF_X_ASUM], xmm0

    movsd xmm0, [rbp+OFF_X_A1]
    divsd xmm0, [rbp+OFF_X_ASUM]
    movsd xmm1, [rbp+OFF_X_A2]
    divsd xmm1, [rbp+OFF_X_ASUM]
    movsd xmm2, [rbp+OFF_X_A3]
    divsd xmm2, [rbp+OFF_X_ASUM]

    movsd xmm3, [rbp+OFF_X_P1]
    mulsd xmm3, xmm0
    movsd xmm4, [rbp+OFF_X_P2]
    mulsd xmm4, xmm1
    addsd xmm3, xmm4
    movsd xmm4, [rbp+OFF_X_P3]
    mulsd xmm4, xmm2
    addsd xmm3, xmm4            /* weighted sum */

    movsd xmm5, [rbp+OFF_X_FC]  /* f_C */
    movsd xmm6, xmm3
    mulsd xmm6, xmm5
    movsd xmm7, QWORD PTR one_const[rip]
    subsd xmm7, xmm5
    movsd xmm9, [rbp+OFF_X_Q0]
    mulsd xmm7, xmm9
    addsd xmm6, xmm7

    movsd xmm0, xmm6
    ret

/* ======================================================================
   compute_Qm: same stencil as Qp, returns Q-_C raw.
   ====================================================================== */
compute_Qm:
    movsd [rbp+OFF_X_FC], xmm0
    mov r8, [rbp+OFF_Q]
    mov r9, rdi
    mov r10, rsi

    mov rax, r9
    sub rax, 2
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm1, [r11 + r10*8]
    movsd [rbp+OFF_X_QM2], xmm1

    mov rax, r9
    sub rax, 1
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm2, [r11 + r10*8]
    movsd [rbp+OFF_X_QM1], xmm2

    mov rax, r9
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm3, [r11 + r10*8]
    movsd [rbp+OFF_X_Q0], xmm3

    mov rax, r9
    add rax, 1
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm4, [r11 + r10*8]
    movsd [rbp+OFF_X_QP1], xmm4

    mov rax, r9
    add rax, 2
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm5, [r11 + r10*8]
    movsd [rbp+OFF_X_QP2], xmm5

    /* M1 = -1/6 qm2 + 5/6 qm1 + 1/3 q0 */
    movsd xmm6, xmm1
    mulsd xmm6, QWORD PTR cneg1_6[rip]
    movsd xmm7, xmm2
    mulsd xmm7, QWORD PTR c5_6[rip]
    addsd xmm6, xmm7
    movsd xmm7, xmm3
    mulsd xmm7, QWORD PTR c1_3[rip]
    addsd xmm6, xmm7
    movsd [rbp+OFF_X_P1], xmm6

    /* M2 = 1/3 qm1 + 5/6 q0 - 1/6 qp1 */
    movsd xmm6, xmm2
    mulsd xmm6, QWORD PTR c1_3[rip]
    movsd xmm7, xmm3
    mulsd xmm7, QWORD PTR c5_6[rip]
    addsd xmm6, xmm7
    movsd xmm7, xmm4
    mulsd xmm7, QWORD PTR cneg1_6[rip]
    addsd xmm6, xmm7
    movsd [rbp+OFF_X_P2], xmm6

    /* M3 = 11/6 q0 - 7/6 qp1 + 1/3 qp2 */
    movsd xmm6, xmm3
    mulsd xmm6, QWORD PTR c11_6[rip]
    movsd xmm7, xmm4
    mulsd xmm7, QWORD PTR c7_6[rip]
    subsd xmm6, xmm7
    movsd xmm7, xmm5
    mulsd xmm7, QWORD PTR c1_3[rip]
    addsd xmm6, xmm7
    movsd [rbp+OFF_X_P3], xmm6

    movsd xmm6, xmm1
    subsd xmm6, xmm2
    subsd xmm6, xmm2
    addsd xmm6, xmm3
    mulsd xmm6, xmm6
    mulsd xmm6, QWORD PTR c13_12[rip]
    movsd xmm7, xmm1
    movsd xmm8, xmm2
    mulsd xmm8, QWORD PTR c4_0[rip]
    subsd xmm7, xmm8
    movsd xmm8, xmm3
    mulsd xmm8, QWORD PTR c3_0[rip]
    addsd xmm7, xmm8
    mulsd xmm7, xmm7
    mulsd xmm7, QWORD PTR c1_4[rip]
    addsd xmm6, xmm7
    movsd [rbp+OFF_X_B1], xmm6

    movsd xmm6, xmm2
    subsd xmm6, xmm3
    subsd xmm6, xmm3
    addsd xmm6, xmm4
    mulsd xmm6, xmm6
    mulsd xmm6, QWORD PTR c13_12[rip]
    movsd xmm7, xmm2
    subsd xmm7, xmm4
    mulsd xmm7, xmm7
    mulsd xmm7, QWORD PTR c1_4[rip]
    addsd xmm6, xmm7
    movsd [rbp+OFF_X_B2], xmm6

    movsd xmm6, xmm3
    subsd xmm6, xmm4
    subsd xmm6, xmm4
    addsd xmm6, xmm5
    mulsd xmm6, xmm6
    mulsd xmm6, QWORD PTR c13_12[rip]
    movsd xmm7, xmm3
    mulsd xmm7, QWORD PTR c3_0[rip]
    movsd xmm8, xmm4
    mulsd xmm8, QWORD PTR c4_0[rip]
    subsd xmm7, xmm8
    addsd xmm7, xmm5
    mulsd xmm7, xmm7
    mulsd xmm7, QWORD PTR c1_4[rip]
    addsd xmm6, xmm7
    movsd [rbp+OFF_X_B3], xmm6

    movsd xmm0, [rbp+OFF_X_B1]
    movsd xmm1, [rbp+OFF_X_B3]
    subsd xmm0, xmm1
    movsd xmm2, xmm0
    xorpd xmm3, xmm3
    subsd xmm3, xmm2
    maxsd xmm0, xmm3
    movsd [rbp+OFF_X_TAU], xmm0

    /* g^- = (0.3, 0.6, 0.1) */
    movsd xmm1, [rbp+OFF_X_B1]
    addsd xmm1, QWORD PTR eps36[rip]
    movsd xmm2, [rbp+OFF_X_TAU]
    divsd xmm2, xmm1
    addsd xmm2, QWORD PTR one_const[rip]
    mulsd xmm2, QWORD PTR gm1[rip]
    movsd [rbp+OFF_X_A1], xmm2

    movsd xmm1, [rbp+OFF_X_B2]
    addsd xmm1, QWORD PTR eps36[rip]
    movsd xmm2, [rbp+OFF_X_TAU]
    divsd xmm2, xmm1
    addsd xmm2, QWORD PTR one_const[rip]
    mulsd xmm2, QWORD PTR gm2[rip]
    movsd [rbp+OFF_X_A2], xmm2

    movsd xmm1, [rbp+OFF_X_B3]
    addsd xmm1, QWORD PTR eps36[rip]
    movsd xmm2, [rbp+OFF_X_TAU]
    divsd xmm2, xmm1
    addsd xmm2, QWORD PTR one_const[rip]
    mulsd xmm2, QWORD PTR gm3[rip]
    movsd [rbp+OFF_X_A3], xmm2

    movsd xmm0, [rbp+OFF_X_A1]
    addsd xmm0, [rbp+OFF_X_A2]
    addsd xmm0, [rbp+OFF_X_A3]
    movsd [rbp+OFF_X_ASUM], xmm0

    movsd xmm0, [rbp+OFF_X_A1]
    divsd xmm0, [rbp+OFF_X_ASUM]
    movsd xmm1, [rbp+OFF_X_A2]
    divsd xmm1, [rbp+OFF_X_ASUM]
    movsd xmm2, [rbp+OFF_X_A3]
    divsd xmm2, [rbp+OFF_X_ASUM]

    movsd xmm3, [rbp+OFF_X_P1]
    mulsd xmm3, xmm0
    movsd xmm4, [rbp+OFF_X_P2]
    mulsd xmm4, xmm1
    addsd xmm3, xmm4
    movsd xmm4, [rbp+OFF_X_P3]
    mulsd xmm4, xmm2
    addsd xmm3, xmm4

    movsd xmm5, [rbp+OFF_X_FC]
    movsd xmm6, xmm3
    mulsd xmm6, xmm5
    movsd xmm7, QWORD PTR one_const[rip]
    subsd xmm7, xmm5
    movsd xmm9, [rbp+OFF_X_Q0]
    mulsd xmm7, xmm9
    addsd xmm6, xmm7

    movsd xmm0, xmm6
    ret

/* ======================================================================
   riemann_flux: rdi = V_L ptr (7 doubles), rsi = V_R ptr (7 doubles).
   Uses tiny/hybrid/H from [rbp+...]. Writes result into [rbp+OFF_FRESULT .. +40).
   ====================================================================== */
riemann_flux:
    mov r12, rdi   /* V_L */
    mov r13, rsi   /* V_R */

    movsd xmm0, [r12+0*8]
    movsd [rbp+OFF_R_RHOL], xmm0
    movsd xmm0, [r12+1*8]
    movsd [rbp+OFF_R_UL], xmm0
    movsd xmm0, [r12+2*8]
    movsd [rbp+OFF_R_VL], xmm0
    movsd xmm0, [r12+3*8]
    movsd [rbp+OFF_R_WL], xmm0
    movsd xmm0, [r12+4*8]
    movsd [rbp+OFF_R_PL], xmm0
    movsd xmm0, [r12+5*8]
    movsd [rbp+OFF_R_GL], xmm0
    movsd xmm0, [r12+6*8]
    movsd [rbp+OFF_R_EPL], xmm0

    movsd xmm0, [r13+0*8]
    movsd [rbp+OFF_R_RHOR], xmm0
    movsd xmm0, [r13+1*8]
    movsd [rbp+OFF_R_UR], xmm0
    movsd xmm0, [r13+2*8]
    movsd [rbp+OFF_R_VR], xmm0
    movsd xmm0, [r13+3*8]
    movsd [rbp+OFF_R_WR], xmm0
    movsd xmm0, [r13+4*8]
    movsd [rbp+OFF_R_PR], xmm0
    movsd xmm0, [r13+5*8]
    movsd [rbp+OFF_R_GR], xmm0
    movsd xmm0, [r13+6*8]
    movsd [rbp+OFF_R_EPR], xmm0

    /* zero-flux check */
    mov r11, 0
    xorpd xmm1, xmm1
    movsd xmm0, [rbp+OFF_TINY]
    movsd [rbp+OFF_X_FC], xmm0  /* reuse as tiny scratch, safe: recon finished */

    movsd xmm2, [rbp+OFF_R_RHOL]
    comisd xmm2, xmm1
    jbe .rf_c1
    comisd xmm2, [rbp+OFF_X_FC]
    jae .rf_c1
    mov r11, 1
.rf_c1:
    movsd xmm2, [rbp+OFF_R_RHOR]
    comisd xmm2, xmm1
    jbe .rf_c2
    comisd xmm2, [rbp+OFF_X_FC]
    jae .rf_c2
    mov r11, 1
.rf_c2:
    movsd xmm2, [rbp+OFF_R_PL]
    comisd xmm2, xmm1
    jbe .rf_c3
    comisd xmm2, [rbp+OFF_X_FC]
    jae .rf_c3
    mov r11, 1
.rf_c3:
    movsd xmm2, [rbp+OFF_R_PR]
    comisd xmm2, xmm1
    jbe .rf_c4
    comisd xmm2, [rbp+OFF_X_FC]
    jae .rf_c4
    mov r11, 1
.rf_c4:
    cmp r11, 1
    je .rf_zero_flux

    /* c_L, c_R */
    movsd xmm0, [rbp+OFF_R_GL]
    mulsd xmm0, [rbp+OFF_R_PL]
    divsd xmm0, [rbp+OFF_R_RHOL]
    sqrtsd xmm0, xmm0
    movsd [rbp+OFF_R_CL], xmm0

    movsd xmm0, [rbp+OFF_R_GR]
    mulsd xmm0, [rbp+OFF_R_PR]
    divsd xmm0, [rbp+OFF_R_RHOR]
    sqrtsd xmm0, xmm0
    movsd [rbp+OFF_R_CR], xmm0

    /* S_L = min(u_L-c_L, u_R-c_R) */
    movsd xmm0, [rbp+OFF_R_UL]
    subsd xmm0, [rbp+OFF_R_CL]
    movsd xmm1, [rbp+OFF_R_UR]
    subsd xmm1, [rbp+OFF_R_CR]
    minsd xmm0, xmm1
    movsd [rbp+OFF_R_SL], xmm0

    /* S_R = max(u_L+c_L, u_R+c_R) */
    movsd xmm0, [rbp+OFF_R_UL]
    addsd xmm0, [rbp+OFF_R_CL]
    movsd xmm1, [rbp+OFF_R_UR]
    addsd xmm1, [rbp+OFF_R_CR]
    maxsd xmm0, xmm1
    movsd [rbp+OFF_R_SR], xmm0

    /* E_L = 0.5*rho_L*(u^2+v^2+w^2)+eps_L */
    movsd xmm0, [rbp+OFF_R_UL]
    mulsd xmm0, xmm0
    movsd xmm1, [rbp+OFF_R_VL]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    movsd xmm1, [rbp+OFF_R_WL]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    mulsd xmm0, [rbp+OFF_R_RHOL]
    mulsd xmm0, QWORD PTR half_const[rip]
    addsd xmm0, [rbp+OFF_R_EPL]
    movsd [rbp+OFF_R_EL], xmm0

    movsd xmm0, [rbp+OFF_R_UR]
    mulsd xmm0, xmm0
    movsd xmm1, [rbp+OFF_R_VR]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    movsd xmm1, [rbp+OFF_R_WR]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    mulsd xmm0, [rbp+OFF_R_RHOR]
    mulsd xmm0, QWORD PTR half_const[rip]
    addsd xmm0, [rbp+OFF_R_EPR]
    movsd [rbp+OFF_R_ER], xmm0

    /* cache rho_L*u_L, rho_R*u_R */
    movsd xmm0, [rbp+OFF_R_RHOL]
    mulsd xmm0, [rbp+OFF_R_UL]
    movsd [rbp+OFF_R_UL0], xmm0

    movsd xmm0, [rbp+OFF_R_RHOR]
    mulsd xmm0, [rbp+OFF_R_UR]
    movsd [rbp+OFF_R_UR0], xmm0

    /* q* numerator & denominator */
    movsd xmm0, [rbp+OFF_R_SR]
    subsd xmm0, [rbp+OFF_R_UR]      /* S_R - u_R */
    movsd xmm1, [rbp+OFF_R_UR0]
    mulsd xmm1, xmm0                /* rho_R*u_R*(S_R-u_R) */

    movsd xmm2, [rbp+OFF_R_SL]
    subsd xmm2, [rbp+OFF_R_UL]      /* S_L - u_L */
    movsd xmm3, [rbp+OFF_R_UL0]
    mulsd xmm3, xmm2                /* rho_L*u_L*(S_L-u_L) */

    subsd xmm1, xmm3
    addsd xmm1, [rbp+OFF_R_PL]
    subsd xmm1, [rbp+OFF_R_PR]      /* numerator */

    movsd xmm4, [rbp+OFF_R_SR]
    subsd xmm4, [rbp+OFF_R_UR]
    mulsd xmm4, [rbp+OFF_R_RHOR]    /* rho_R*(S_R-u_R) */

    movsd xmm5, [rbp+OFF_R_SL]
    subsd xmm5, [rbp+OFF_R_UL]
    mulsd xmm5, [rbp+OFF_R_RHOL]    /* rho_L*(S_L-u_L) */

    subsd xmm4, xmm5                /* denominator */
    divsd xmm1, xmm4
    movsd [rbp+OFF_R_QSTAR], xmm1   /* q* */

    /* p* = rho_L*(S_L-u_L)*(q*-u_L) + p_L */
    movsd xmm0, [rbp+OFF_R_SL]
    subsd xmm0, [rbp+OFF_R_UL]
    movsd xmm2, [rbp+OFF_R_QSTAR]
    subsd xmm2, [rbp+OFF_R_UL]
    mulsd xmm0, xmm2
    mulsd xmm0, [rbp+OFF_R_RHOL]
    addsd xmm0, [rbp+OFF_R_PL]
    movsd [rbp+OFF_R_PSTAR], xmm0

    /* F_L */
    movsd xmm0, [rbp+OFF_R_UL0]
    movsd [rbp+OFF_R_FL0], xmm0
    movsd xmm1, xmm0
    mulsd xmm1, [rbp+OFF_R_UL]
    addsd xmm1, [rbp+OFF_R_PL]
    movsd [rbp+OFF_R_FL1], xmm1
    movsd xmm2, xmm0
    mulsd xmm2, [rbp+OFF_R_VL]
    movsd [rbp+OFF_R_FL2], xmm2
    movsd xmm3, xmm0
    mulsd xmm3, [rbp+OFF_R_WL]
    movsd [rbp+OFF_R_FL3], xmm3
    movsd xmm4, [rbp+OFF_R_EL]
    addsd xmm4, [rbp+OFF_R_PL]
    mulsd xmm4, [rbp+OFF_R_UL]
    movsd [rbp+OFF_R_FL4], xmm4

    /* F_R */
    movsd xmm0, [rbp+OFF_R_UR0]
    movsd [rbp+OFF_R_FR0], xmm0
    movsd xmm1, xmm0
    mulsd xmm1, [rbp+OFF_R_UR]
    addsd xmm1, [rbp+OFF_R_PR]
    movsd [rbp+OFF_R_FR1], xmm1
    movsd xmm2, xmm0
    mulsd xmm2, [rbp+OFF_R_VR]
    movsd [rbp+OFF_R_FR2], xmm2
    movsd xmm3, xmm0
    mulsd xmm3, [rbp+OFF_R_WR]
    movsd [rbp+OFF_R_FR3], xmm3
    movsd xmm4, [rbp+OFF_R_ER]
    addsd xmm4, [rbp+OFF_R_PR]
    mulsd xmm4, [rbp+OFF_R_UR]
    movsd [rbp+OFF_R_FR4], xmm4

    /* N_L, D_L, N_R, D_R */
    movsd xmm0, [rbp+OFF_R_SL]
    subsd xmm0, [rbp+OFF_R_UL]
    movsd [rbp+OFF_R_NL], xmm0
    movsd xmm1, [rbp+OFF_R_SL]
    subsd xmm1, [rbp+OFF_R_QSTAR]
    movsd [rbp+OFF_R_DL], xmm1

    movsd xmm0, [rbp+OFF_R_SR]
    subsd xmm0, [rbp+OFF_R_UR]
    movsd [rbp+OFF_R_NR], xmm0
    movsd xmm1, [rbp+OFF_R_SR]
    subsd xmm1, [rbp+OFF_R_QSTAR]
    movsd [rbp+OFF_R_DR], xmm1

    /* U*_L */
    movsd xmm0, [rbp+OFF_R_RHOL]
    mulsd xmm0, [rbp+OFF_R_NL]
    divsd xmm0, [rbp+OFF_R_DL]
    movsd [rbp+OFF_R_RSL], xmm0

    movsd xmm1, xmm0
    mulsd xmm1, [rbp+OFF_R_QSTAR]
    movsd [rbp+OFF_R_MSL], xmm1

    movsd xmm2, xmm0
    mulsd xmm2, [rbp+OFF_R_VL]
    movsd [rbp+OFF_R_VSL], xmm2

    movsd xmm3, xmm0
    mulsd xmm3, [rbp+OFF_R_WL]
    movsd [rbp+OFF_R_WSL], xmm3

    movsd xmm4, [rbp+OFF_R_EL]
    mulsd xmm4, [rbp+OFF_R_NL]
    movsd xmm5, [rbp+OFF_R_PSTAR]
    mulsd xmm5, [rbp+OFF_R_QSTAR]
    addsd xmm4, xmm5
    movsd xmm6, [rbp+OFF_R_PL]
    mulsd xmm6, [rbp+OFF_R_UL]
    subsd xmm4, xmm6
    divsd xmm4, [rbp+OFF_R_DL]
    movsd [rbp+OFF_R_ESL], xmm4

    /* U*_R */
    movsd xmm0, [rbp+OFF_R_RHOR]
    mulsd xmm0, [rbp+OFF_R_NR]
    divsd xmm0, [rbp+OFF_R_DR]
    movsd [rbp+OFF_R_RSR], xmm0

    movsd xmm1, xmm0
    mulsd xmm1, [rbp+OFF_R_QSTAR]
    movsd [rbp+OFF_R_MSR], xmm1

    movsd xmm2, xmm0
    mulsd xmm2, [rbp+OFF_R_VR]
    movsd [rbp+OFF_R_VSR], xmm2

    movsd xmm3, xmm0
    mulsd xmm3, [rbp+OFF_R_WR]
    movsd [rbp+OFF_R_WSR], xmm3

    movsd xmm4, [rbp+OFF_R_ER]
    mulsd xmm4, [rbp+OFF_R_NR]
    movsd xmm5, [rbp+OFF_R_PSTAR]
    mulsd xmm5, [rbp+OFF_R_QSTAR]
    addsd xmm4, xmm5
    movsd xmm6, [rbp+OFF_R_PR]
    mulsd xmm6, [rbp+OFF_R_UR]
    subsd xmm4, xmm6
    divsd xmm4, [rbp+OFF_R_DR]
    movsd [rbp+OFF_R_ESR], xmm4

    /* decision logic */
    xorpd xmm15, xmm15
    mov eax, [rbp+OFF_HYBRID]
    mov ebx, [rbp+OFF_H]
    cmp eax, 0
    je .rf_normal
    cmp ebx, 0
    je .rf_normal

    /* hybrid HLLE-style path */
    movsd xmm1, [rbp+OFF_R_SL]
    comisd xmm1, xmm15
    ja .rf_sel_FL
    movsd xmm2, [rbp+OFF_R_SR]
    comisd xmm2, xmm15
    jb .rf_sel_FR
    jmp .rf_sel_hlle

.rf_normal:
    movsd xmm1, [rbp+OFF_R_SL]
    comisd xmm1, xmm15
    jae .rf_sel_FL
    movsd xmm2, [rbp+OFF_R_QSTAR]
    comisd xmm2, xmm15
    jae .rf_sel_starL
    movsd xmm3, [rbp+OFF_R_SR]
    comisd xmm3, xmm15
    jae .rf_sel_starR
    jmp .rf_sel_FR

.rf_sel_FL:
    movsd xmm0, [rbp+OFF_R_FL0]
    movsd [rbp+OFF_FRESULT+0*8], xmm0
    movsd xmm0, [rbp+OFF_R_FL1]
    movsd [rbp+OFF_FRESULT+1*8], xmm0
    movsd xmm0, [rbp+OFF_R_FL2]
    movsd [rbp+OFF_FRESULT+2*8], xmm0
    movsd xmm0, [rbp+OFF_R_FL3]
    movsd [rbp+OFF_FRESULT+3*8], xmm0
    movsd xmm0, [rbp+OFF_R_FL4]
    movsd [rbp+OFF_FRESULT+4*8], xmm0
    ret

.rf_sel_FR:
    movsd xmm0, [rbp+OFF_R_FR0]
    movsd [rbp+OFF_FRESULT+0*8], xmm0
    movsd xmm0, [rbp+OFF_R_FR1]
    movsd [rbp+OFF_FRESULT+1*8], xmm0
    movsd xmm0, [rbp+OFF_R_FR2]
    movsd [rbp+OFF_FRESULT+2*8], xmm0
    movsd xmm0, [rbp+OFF_R_FR3]
    movsd [rbp+OFF_FRESULT+3*8], xmm0
    movsd xmm0, [rbp+OFF_R_FR4]
    movsd [rbp+OFF_FRESULT+4*8], xmm0
    ret

.rf_sel_starL:
    /* F_L + S_L*(U*_L - U_L) ; U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L) */
    movsd xmm0, [rbp+OFF_R_RSL]
    subsd xmm0, [rbp+OFF_R_RHOL]
    mulsd xmm0, [rbp+OFF_R_SL]
    addsd xmm0, [rbp+OFF_R_FL0]
    movsd [rbp+OFF_FRESULT+0*8], xmm0

    movsd xmm0, [rbp+OFF_R_MSL]
    subsd xmm0, [rbp+OFF_R_UL0]
    mulsd xmm0, [rbp+OFF_R_SL]
    addsd xmm0, [rbp+OFF_R_FL1]
    movsd [rbp+OFF_FRESULT+1*8], xmm0

    movsd xmm0, [rbp+OFF_R_RHOL]
    mulsd xmm0, [rbp+OFF_R_VL]
    movsd xmm1, [rbp+OFF_R_VSL]
    subsd xmm1, xmm0
    mulsd xmm1, [rbp+OFF_R_SL]
    addsd xmm1, [rbp+OFF_R_FL2]
    movsd [rbp+OFF_FRESULT+2*8], xmm1

    movsd xmm0, [rbp+OFF_R_RHOL]
    mulsd xmm0, [rbp+OFF_R_WL]
    movsd xmm1, [rbp+OFF_R_WSL]
    subsd xmm1, xmm0
    mulsd xmm1, [rbp+OFF_R_SL]
    addsd xmm1, [rbp+OFF_R_FL3]
    movsd [rbp+OFF_FRESULT+3*8], xmm1

    movsd xmm0, [rbp+OFF_R_ESL]
    subsd xmm0, [rbp+OFF_R_EL]
    mulsd xmm0, [rbp+OFF_R_SL]
    addsd xmm0, [rbp+OFF_R_FL4]
    movsd [rbp+OFF_FRESULT+4*8], xmm0
    ret

.rf_sel_starR:
    movsd xmm0, [rbp+OFF_R_RSR]
    subsd xmm0, [rbp+OFF_R_RHOR]
    mulsd xmm0, [rbp+OFF_R_SR]
    addsd xmm0, [rbp+OFF_R_FR0]
    movsd [rbp+OFF_FRESULT+0*8], xmm0

    movsd xmm0, [rbp+OFF_R_MSR]
    subsd xmm0, [rbp+OFF_R_UR0]
    mulsd xmm0, [rbp+OFF_R_SR]
    addsd xmm0, [rbp+OFF_R_FR1]
    movsd [rbp+OFF_FRESULT+1*8], xmm0

    movsd xmm0, [rbp+OFF_R_RHOR]
    mulsd xmm0, [rbp+OFF_R_VR]
    movsd xmm1, [rbp+OFF_R_VSR]
    subsd xmm1, xmm0
    mulsd xmm1, [rbp+OFF_R_SR]
    addsd xmm1, [rbp+OFF_R_FR2]
    movsd [rbp+OFF_FRESULT+2*8], xmm1

    movsd xmm0, [rbp+OFF_R_RHOR]
    mulsd xmm0, [rbp+OFF_R_WR]
    movsd xmm1, [rbp+OFF_R_WSR]
    subsd xmm1, xmm0
    mulsd xmm1, [rbp+OFF_R_SR]
    addsd xmm1, [rbp+OFF_R_FR3]
    movsd [rbp+OFF_FRESULT+3*8], xmm1

    movsd xmm0, [rbp+OFF_R_ESR]
    subsd xmm0, [rbp+OFF_R_ER]
    mulsd xmm0, [rbp+OFF_R_SR]
    addsd xmm0, [rbp+OFF_R_FR4]
    movsd [rbp+OFF_FRESULT+4*8], xmm0
    ret

.rf_sel_hlle:
    /* (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L)) / (S_R - S_L) */
    movsd xmm7, [rbp+OFF_R_SR]
    subsd xmm7, [rbp+OFF_R_SL]
    movsd [rbp+OFF_X_FC], xmm7    /* denom, reuse scratch slot */

    movsd xmm6, [rbp+OFF_R_SR]
    mulsd xmm6, [rbp+OFF_R_SL]    /* S_R*S_L */

    /* comp0 */
    movsd xmm0, [rbp+OFF_R_SR]
    mulsd xmm0, [rbp+OFF_R_FL0]
    movsd xmm1, [rbp+OFF_R_SL]
    mulsd xmm1, [rbp+OFF_R_FR0]
    subsd xmm0, xmm1
    movsd xmm2, [rbp+OFF_R_RHOR]
    subsd xmm2, [rbp+OFF_R_RHOL]
    mulsd xmm2, xmm6
    addsd xmm0, xmm2
    divsd xmm0, [rbp+OFF_X_FC]
    movsd [rbp+OFF_FRESULT+0*8], xmm0

    /* comp1 */
    movsd xmm0, [rbp+OFF_R_SR]
    mulsd xmm0, [rbp+OFF_R_FL1]
    movsd xmm1, [rbp+OFF_R_SL]
    mulsd xmm1, [rbp+OFF_R_FR1]
    subsd xmm0, xmm1
    movsd xmm2, [rbp+OFF_R_UR0]
    subsd xmm2, [rbp+OFF_R_UL0]
    mulsd xmm2, xmm6
    addsd xmm0, xmm2
    divsd xmm0, [rbp+OFF_X_FC]
    movsd [rbp+OFF_FRESULT+1*8], xmm0

    /* comp2 : rho*v */
    movsd xmm0, [rbp+OFF_R_SR]
    mulsd xmm0, [rbp+OFF_R_FL2]
    movsd xmm1, [rbp+OFF_R_SL]
    mulsd xmm1, [rbp+OFF_R_FR2]
    subsd xmm0, xmm1
    movsd xmm2, [rbp+OFF_R_RHOR]
    mulsd xmm2, [rbp+OFF_R_VR]
    movsd xmm3, [rbp+OFF_R_RHOL]
    mulsd xmm3, [rbp+OFF_R_VL]
    subsd xmm2, xmm3
    mulsd xmm2, xmm6
    addsd xmm0, xmm2
    divsd xmm0, [rbp+OFF_X_FC]
    movsd [rbp+OFF_FRESULT+2*8], xmm0

    /* comp3 : rho*w */
    movsd xmm0, [rbp+OFF_R_SR]
    mulsd xmm0, [rbp+OFF_R_FL3]
    movsd xmm1, [rbp+OFF_R_SL]
    mulsd xmm1, [rbp+OFF_R_FR3]
    subsd xmm0, xmm1
    movsd xmm2, [rbp+OFF_R_RHOR]
    mulsd xmm2, [rbp+OFF_R_WR]
    movsd xmm3, [rbp+OFF_R_RHOL]
    mulsd xmm3, [rbp+OFF_R_WL]
    subsd xmm2, xmm3
    mulsd xmm2, xmm6
    addsd xmm0, xmm2
    divsd xmm0, [rbp+OFF_X_FC]
    movsd [rbp+OFF_FRESULT+3*8], xmm0

    /* comp4 : E */
    movsd xmm0, [rbp+OFF_R_SR]
    mulsd xmm0, [rbp+OFF_R_FL4]
    movsd xmm1, [rbp+OFF_R_SL]
    mulsd xmm1, [rbp+OFF_R_FR4]
    subsd xmm0, xmm1
    movsd xmm2, [rbp+OFF_R_ER]
    subsd xmm2, [rbp+OFF_R_EL]
    mulsd xmm2, xmm6
    addsd xmm0, xmm2
    divsd xmm0, [rbp+OFF_X_FC]
    movsd [rbp+OFF_FRESULT+4*8], xmm0
    ret

.rf_zero_flux:
    xorpd xmm0, xmm0
    movsd [rbp+OFF_FRESULT+0*8], xmm0
    movsd [rbp+OFF_FRESULT+1*8], xmm0
    movsd [rbp+OFF_FRESULT+2*8], xmm0
    movsd [rbp+OFF_FRESULT+3*8], xmm0
    movsd [rbp+OFF_FRESULT+4*8], xmm0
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
