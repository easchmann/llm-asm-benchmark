/* call-id: 779961 */
.text
.globl ni_faceflux
.type ni_faceflux,@function

.equ O_N,          0
.equ O_Q,          8
.equ O_SHOCK,      16
.equ O_HYBRID,     24
.equ O_TINY,       32
.equ O_SMALLDENS,  40
.equ O_SMALLPRES,  48
.equ O_CVISC,      56
.equ O_FLUX,       64
.equ O_C,          72
.equ O_F,          80
.equ O_PREVP,      88
.equ O_QM,         144
.equ O_QP,         200
.equ O_S0,         256
.equ O_S1,         264
.equ O_S2,         272
.equ O_S3,         280
.equ O_S4,         288
.equ O_CP1,        296
.equ O_CP2,        304
.equ O_CP3,        312
.equ O_CM1,        320
.equ O_CM2,        328
.equ O_CM3,        336
.equ O_B1,         344
.equ O_B2,         352
.equ O_B3,         360
.equ O_TAU,        368
.equ O_W1,         376
.equ O_W2,         384
.equ O_W3,         392
.equ O_SUM,        400
.equ O_UP,         408
.equ O_UM,         416
.equ O_UL,         424
.equ O_UR,         464
.equ O_FL,         504
.equ O_FR,         544
.equ O_US,         584
.equ O_UA,         624
.equ O_UB,         664
.equ O_F5,         704
.equ O_T0,         744
.equ O_T1,         752
.equ O_T2,         760
.equ O_T3,         768
.equ O_SL,         776
.equ O_SR,         784
.equ O_PL,         792
.equ O_PR,         800
.equ O_HLLFLAG,    808
.equ FRAME_SIZE,   864

.section .rodata
.align 16
.Lmaskabs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
.Lc_1: .double 1.0
.Lc_0: .double 0.0
.Lc_half: .double 0.5
.Lc_tiny99: .double 1e-99
.Lc_tiny36: .double 1e-36
.Lc_085: .double 0.85
.Lc_010: .double 0.10
.Lc_075: .double 0.75
.Lc_050: .double 0.50
.Lc_2: .double 2.0
.Lc_3: .double 3.0
.Lc_4: .double 4.0
.Lc_5: .double 5.0
.Lc_7: .double 7.0
.Lc_11: .double 11.0
.Lc_13_12: .double 1.0833333333333333333
.Lc_quarter: .double 0.25
.Lc_sixth: .double 0.16666666666666666667
.Lc_w1up: .double 0.1
.Lc_w2up: .double 0.6
.Lc_w3up: .double 0.3
.Lc_w1um: .double 0.3
.Lc_w2um: .double 0.6
.Lc_w3um: .double 0.1

.text

ni_faceflux:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, FRAME_SIZE + 32
    lea r15, [rsp + 31]
    and r15, -32

    mov [r15 + O_N], rdi
    mov [r15 + O_Q], rsi
    mov [r15 + O_SHOCK], rdx
    mov [r15 + O_HYBRID], rcx
    movsd [r15 + O_TINY], xmm0
    movsd [r15 + O_SMALLDENS], xmm1
    movsd [r15 + O_SMALLPRES], xmm2
    movsd [r15 + O_CVISC], xmm3
    mov [r15 + O_FLUX], r8

    mov qword [r15 + O_C], -1

.Louter_loop:
    mov rax, [r15 + O_C]
    cmp rax, [r15 + O_N]
    jg .Louter_done

    mov r13, [r15 + O_Q]
    mov r12, rax

    /* ============ flattening ============ */
    lea rbx, [r12 + 4]
    imul rbx, rbx, 56
    movsd xmm0, [r13 + rbx + 32]
    lea rbx, [r12 + 2]
    imul rbx, rbx, 56
    movsd xmm1, [r13 + rbx + 32]
    subsd xmm0, xmm1
    movdqa xmm2, [rip + .Lmaskabs]
    andpd xmm0, xmm2
    movsd [r15 + O_T0], xmm0

    lea rbx, [r12 + 5]
    imul rbx, rbx, 56
    movsd xmm0, [r13 + rbx + 32]
    lea rbx, [r12 + 1]
    imul rbx, rbx, 56
    movsd xmm1, [r13 + rbx + 32]
    subsd xmm0, xmm1
    andpd xmm0, xmm2
    movsd [r15 + O_T1], xmm0

    movsd xmm0, [r15 + O_T1]
    movsd xmm1, [rip + .Lc_tiny99]
    comisd xmm0, xmm1
    ja .Lfl_keepdp2
    movsd xmm0, xmm1
.Lfl_keepdp2:
    movsd xmm1, [r15 + O_T0]
    divsd xmm1, xmm0
    movsd [r15 + O_T2], xmm1

    lea rbx, [r12 + 3]
    imul rbx, rbx, 56
    movsd xmm0, [r13 + rbx + 40]
    movsd xmm1, [r13 + rbx + 32]
    mulsd xmm0, xmm1
    movsd xmm1, [r15 + O_T0]
    divsd xmm1, xmm0
    movsd [r15 + O_T3], xmm1

    movsd xmm0, [rip + .Lc_085]
    movsd xmm1, [r15 + O_T2]
    subsd xmm0, xmm1
    movsd xmm1, [rip + .Lc_010]
    divsd xmm0, xmm1
    movsd xmm1, [rip + .Lc_1]
    comisd xmm0, xmm1
    jbe .Lfl_a_notgt1
    movsd xmm0, xmm1
.Lfl_a_notgt1:
    movsd xmm1, [rip + .Lc_0]
    comisd xmm0, xmm1
    jae .Lfl_a_notlt0
    movsd xmm0, xmm1
.Lfl_a_notlt0:
    movsd [r15 + O_T0], xmm0

    movsd xmm0, [rip + .Lc_1]
    movsd [r15 + O_F], xmm0

    lea rbx, [r12 + 4]
    imul rbx, rbx, 56
    movsd xmm0, [r13 + rbx + 8]
    lea rbx, [r12 + 3]
    imul rbx, rbx, 56
    movsd xmm1, [r13 + rbx + 8]
    comisd xmm0, xmm1
    jae .Lfl_skip_fz

    movsd xmm0, [rip + .Lc_075]
    movsd xmm1, [r15 + O_T3]
    subsd xmm0, xmm1
    movsd xmm1, [rip + .Lc_050]
    divsd xmm0, xmm1
    movsd xmm1, [rip + .Lc_1]
    comisd xmm0, xmm1
    jbe .Lfl_fz_ok
    movsd xmm0, xmm1
.Lfl_fz_ok:
    movsd xmm1, [r15 + O_T0]
    comisd xmm0, xmm1
    jbe .Lfl_f_is_a
    movsd [r15 + O_F], xmm0
    jmp .Lfl_after
.Lfl_f_is_a:
    movsd [r15 + O_F], xmm1
.Lfl_after:
.Lfl_skip_fz:
    movsd xmm0, [r15 + O_F]
    movsd xmm1, [rip + .Lc_1]
    comisd xmm0, xmm1
    jbe .Lflattening_done
    movsd [r15 + O_F], xmm1
.Lflattening_done:

    /* ============ reconstruct ============ */
    xor r14, r14
.Lrec_loop:
    cmp r14, 7
    jge .Lrec_done

    lea rbx, [r12 + 1]
    imul rbx, rbx, 56
    lea rax, [rbx + r14*8]
    movsd xmm0, [r13 + rax]
    movsd [r15 + O_S0], xmm0

    lea rbx, [r12 + 2]
    imul rbx, rbx, 56
    lea rax, [rbx + r14*8]
    movsd xmm0, [r13 + rax]
    movsd [r15 + O_S1], xmm0

    lea rbx, [r12 + 3]
    imul rbx, rbx, 56
    lea rax, [rbx + r14*8]
    movsd xmm0, [r13 + rax]
    movsd [r15 + O_S2], xmm0

    lea rbx, [r12 + 4]
    imul rbx, rbx, 56
    lea rax, [rbx + r14*8]
    movsd xmm0, [r13 + rax]
    movsd [r15 + O_S3], xmm0

    lea rbx, [r12 + 5]
    imul rbx, rbx, 56
    lea rax, [rbx + r14*8]
    movsd xmm0, [r13 + rax]
    movsd [r15 + O_S4], xmm0

    movsd xmm0, [r15 + O_S0]
    mulsd xmm0, [rip + .Lc_2]
    movsd xmm1, [r15 + O_S1]
    mulsd xmm1, [rip + .Lc_7]
    subsd xmm0, xmm1
    movsd xmm1, [r15 + O_S2]
    mulsd xmm1, [rip + .Lc_11]
    addsd xmm0, xmm1
    mulsd xmm0, [rip + .Lc_sixth]
    movsd [r15 + O_CP1], xmm0

    movsd xmm0, [r15 + O_S1]
    xorpd xmm1, xmm1
    subsd xmm1, xmm0
    movsd xmm0, [r15 + O_S2]
    mulsd xmm0, [rip + .Lc_5]
    addsd xmm1, xmm0
    movsd xmm0, [r15 + O_S3]
    mulsd xmm0, [rip + .Lc_2]
    addsd xmm1, xmm0
    mulsd xmm1, [rip + .Lc_sixth]
    movsd [r15 + O_CP2], xmm1

    movsd xmm0, [r15 + O_S2]
    mulsd xmm0, [rip + .Lc_2]
    movsd xmm1, [r15 + O_S3]
    mulsd xmm1, [rip + .Lc_5]
    addsd xmm0, xmm1
    movsd xmm1, [r15 + O_S4]
    subsd xmm0, xmm1
    mulsd xmm0, [rip + .Lc_sixth]
    movsd [r15 + O_CP3], xmm0

    movsd xmm0, [r15 + O_S0]
    xorpd xmm1, xmm1
    subsd xmm1, xmm0
    movsd xmm0, [r15 + O_S1]
    mulsd xmm0, [rip + .Lc_5]
    addsd xmm1, xmm0
    movsd xmm0, [r15 + O_S2]
    mulsd xmm0, [rip + .Lc_2]
    addsd xmm1, xmm0
    mulsd xmm1, [rip + .Lc_sixth]
    movsd [r15 + O_CM1], xmm1

    movsd xmm0, [r15 + O_S1]
    mulsd xmm0, [rip + .Lc_2]
    movsd xmm1, [r15 + O_S2]
    mulsd xmm1, [rip + .Lc_5]
    addsd xmm0, xmm1
    movsd xmm1, [r15 + O_S3]
    subsd xmm0, xmm1
    mulsd xmm0, [rip + .Lc_sixth]
    movsd [r15 + O_CM2], xmm0

    movsd xmm0, [r15 + O_S2]
    mulsd xmm0, [rip + .Lc_11]
    movsd xmm1, [r15 + O_S3]
    mulsd xmm1, [rip + .Lc_7]
    subsd xmm0, xmm1
    movsd xmm1, [r15 + O_S4]
    mulsd xmm1, [rip + .Lc_2]
    addsd xmm0, xmm1
    mulsd xmm0, [rip + .Lc_sixth]
    movsd [r15 + O_CM3], xmm0

    movsd xmm0, [r15 + O_S0]
    movsd xmm1, [r15 + O_S1]
    mulsd xmm1, [rip + .Lc_2]
    subsd xmm0, xmm1
    movsd xmm1, [r15 + O_S2]
    addsd xmm0, xmm1
    movsd xmm2, xmm0
    mulsd xmm2, xmm2
    mulsd xmm2, [rip + .Lc_13_12]

    movsd xmm0, [r15 + O_S0]
    movsd xmm1, [r15 + O_S1]
    mulsd xmm1, [rip + .Lc_4]
    subsd xmm0, xmm1
    movsd xmm1, [r15 + O_S2]
    mulsd xmm1, [rip + .Lc_3]
    addsd xmm0, xmm1
    mulsd xmm0, xmm0
    mulsd xmm0, [rip + .Lc_quarter]
    addsd xmm2, xmm0
    movsd [r15 + O_B1], xmm2

    movsd xmm0, [r15 + O_S1]
    movsd xmm1, [r15 + O_S2]
    mulsd xmm1, [rip + .Lc_2]
    subsd xmm0, xmm1
    movsd xmm1, [r15 + O_S3]
    addsd xmm0, xmm1
    movsd xmm2, xmm0
    mulsd xmm2, xmm2
    mulsd xmm2, [rip + .Lc_13_12]

    movsd xmm0, [r15 + O_S1]
    movsd xmm1, [r15 + O_S3]
    subsd xmm0, xmm1
    mulsd xmm0, xmm0
    mulsd xmm0, [rip + .Lc_quarter]
    addsd xmm2, xmm0
    movsd [r15 + O_B2], xmm2

    movsd xmm0, [r15 + O_S2]
    movsd xmm1, [r15 + O_S3]
    mulsd xmm1, [rip + .Lc_2]
    subsd xmm0, xmm1
    movsd xmm1, [r15 + O_S4]
    addsd xmm0, xmm1
    movsd xmm2, xmm0
    mulsd xmm2, xmm2
    mulsd xmm2, [rip + .Lc_13_12]

    movsd xmm0, [r15 + O_S2]
    mulsd xmm0, [rip + .Lc_3]
    movsd xmm1, [r15 + O_S3]
    mulsd xmm1, [rip + .Lc_4]
    subsd xmm0, xmm1
    movsd xmm1, [r15 + O_S4]
    addsd xmm0, xmm1
    mulsd xmm0, xmm0
    mulsd xmm0, [rip + .Lc_quarter]
    addsd xmm2, xmm0
    movsd [r15 + O_B3], xmm2

    movsd xmm0, [r15 + O_B1]
    movsd xmm1, [r15 + O_B3]
    subsd xmm0, xmm1
    movdqa xmm2, [rip + .Lmaskabs]
    andpd xmm0, xmm2
    movsd [r15 + O_TAU], xmm0

    movsd xmm0, [r15 + O_B1]
    addsd xmm0, [rip + .Lc_tiny36]
    movsd xmm1, [r15 + O_TAU]
    divsd xmm1, xmm0
    movsd xmm0, [rip + .Lc_1]
    addsd xmm0, xmm1
    movsd [r15 + O_B1], xmm0

    movsd xmm0, [r15 + O_B2]
    addsd xmm0, [rip + .Lc_tiny36]
    movsd xmm1, [r15 + O_TAU]
    divsd xmm1, xmm0
    movsd xmm0, [rip + .Lc_1]
    addsd xmm0, xmm1
    movsd [r15 + O_B2], xmm0

    movsd xmm0, [r15 + O_B3]
    addsd xmm0, [rip + .Lc_tiny36]
    movsd xmm1, [r15 + O_TAU]
    divsd xmm1, xmm0
    movsd xmm0, [rip + .Lc_1]
    addsd xmm0, xmm1
    movsd [r15 + O_B3], xmm0

    movsd xmm0, [r15 + O_B1]
    mulsd xmm0, [rip + .Lc_w1up]
    movsd [r15 + O_W1], xmm0
    movsd xmm0, [r15 + O_B2]
    mulsd xmm0, [rip + .Lc_w2up]
    movsd [r15 + O_W2], xmm0
    movsd xmm0, [r15 + O_B3]
    mulsd xmm0, [rip + .Lc_w3up]
    movsd [r15 + O_W3], xmm0
    movsd xmm0, [r15 + O_W1]
    addsd xmm0, [r15 + O_W2]
    addsd xmm0, [r15 + O_W3]
    movsd [r15 + O_SUM], xmm0

    movsd xmm0, [r15 + O_W1]
    divsd xmm0, [r15 + O_SUM]
    mulsd xmm0, [r15 + O_CP1]
    movsd xmm1, [r15 + O_W2]
    divsd xmm1, [r15 + O_SUM]
    mulsd xmm1, [r15 + O_CP2]
    addsd xmm0, xmm1
    movsd xmm1, [r15 + O_W3]
    divsd xmm1, [r15 + O_SUM]
    mulsd xmm1, [r15 + O_CP3]
    addsd xmm0, xmm1
    movsd [r15 + O_UP], xmm0

    movsd xmm0, [r15 + O_B1]
    mulsd xmm0, [rip + .Lc_w1um]
    movsd [r15 + O_W1], xmm0
    movsd xmm0, [r15 + O_B2]
    mulsd xmm0, [rip + .Lc_w2um]
    movsd [r15 + O_W2], xmm0
    movsd xmm0, [r15 + O_B3]
    mulsd xmm0, [rip + .Lc_w3um]
    movsd [r15 + O_W3], xmm0
    movsd xmm0, [r15 + O_W1]
    addsd xmm0, [r15 + O_W2]
    addsd xmm0, [r15 + O_W3]
    movsd [r15 + O_SUM], xmm0

    movsd xmm0, [r15 + O_W1]
    divsd xmm0, [r15 + O_SUM]
    mulsd xmm0, [r15 + O_CM1]
    movsd xmm1, [r15 + O_W2]
    divsd xmm1, [r15 + O_SUM]
    mulsd xmm1, [r15 + O_CM2]
    addsd xmm0, xmm1
    movsd xmm1, [r15 + O_W3]
    divsd xmm1, [r15 + O_SUM]
    mulsd xmm1, [r15 + O_CM3]
    addsd xmm0, xmm1
    movsd [r15 + O_UM], xmm0

    movsd xmm0, [r15 + O_F]
    movsd xmm1, [r15 + O_UM]
    mulsd xmm1, xmm0
    movsd xmm2, [rip + .Lc_1]
    subsd xmm2, xmm0
    movsd xmm3, [r15 + O_S2]
    mulsd xmm3, xmm2
    addsd xmm1, xmm3
    movsd [r15 + O_UM], xmm1

    movsd xmm0, [r15 + O_F]
    movsd xmm1, [r15 + O_UP]
    mulsd xmm1, xmm0
    movsd xmm2, [rip + .Lc_1]
    subsd xmm2, xmm0
    movsd xmm3, [r15 + O_S2]
    mulsd xmm3, xmm2
    addsd xmm1, xmm3
    movsd [r15 + O_UP], xmm1

    movsd xmm0, [r15 + O_UP]
    movsd xmm1, [r15 + O_S2]
    movsd xmm2, xmm0
    subsd xmm2, xmm1
    movsd xmm3, xmm1
    movsd xmm4, [r15 + O_UM]
    subsd xmm3, xmm4
    mulsd xmm2, xmm3
    movsd xmm3, [rip + .Lc_0]
    comisd xmm2, xmm3
    ja .Lrec_nomono
    movsd [r15 + O_UM], xmm1
    movsd [r15 + O_UP], xmm1
.Lrec_nomono:

    lea rax, [r15 + O_QM]
    movsd xmm0, [r15 + O_UM]
    movsd [rax + r14*8], xmm0
    lea rax, [r15 + O_QP]
    movsd xmm0, [r15 + O_UP]
    movsd [rax + r14*8], xmm0

    inc r14
    jmp .Lrec_loop

.Lrec_done:
    movsd xmm0, [r15 + O_QM + 0]
    movsd xmm1, [r15 + O_SMALLDENS]
    comisd xmm0, xmm1
    jae .Lqm_dens_ok
    movsd [r15 + O_QM + 0], xmm1
.Lqm_dens_ok:
    movsd xmm0, [r15 + O_QM + 32]
    movsd xmm1, [r15 + O_SMALLPRES]
    comisd xmm0, xmm1
    jae .Lqm_pres_ok
    movsd [r15 + O_QM + 32], xmm1
.Lqm_pres_ok:
    movsd xmm0, [r15 + O_QP + 0]
    movsd xmm1, [r15 + O_SMALLDENS]
    comisd xmm0, xmm1
    jae .Lqp_dens_ok
    movsd [r15 + O_QP + 0], xmm1
.Lqp_dens_ok:
    movsd xmm0, [r15 + O_QP + 32]
    movsd xmm1, [r15 + O_SMALLPRES]
    comisd xmm0, xmm1
    jae .Lqp_pres_ok
    movsd [r15 + O_QP + 32], xmm1
.Lqp_pres_ok:

    cmp r12, 0
    jl .Lskip_face

    xor r8, r8
    mov rcx, [r15 + O_HYBRID]
    test rcx, rcx
    jz .Lhll_zero
    mov rdx, [r15 + O_SHOCK]
    mov rax, r12
    inc rax
    mov rbx, [rdx + rax*8]
    mov rax, r12
    mov rcx, [rdx + rax*8 + 8]
    or rbx, rcx
    jz .Lhll_zero
    mov r8, 1
.Lhll_zero:
    mov [r15 + O_HLLFLAG], r8

    lea rax, [r15 + O_PREVP]
    mov [r15 + O_PL], rax
    lea rax, [r15 + O_QM]
    mov [r15 + O_PR], rax

    mov rsi, [r15 + O_PL]
    mov rdi, [r15 + O_PR]

    movsd xmm0, [rsi + 0]
    movsd xmm1, [rdi + 0]
    comisd xmm0, xmm1
    jbe .Lm1
    movsd xmm0, xmm1
.Lm1:
    movsd xmm1, [rsi + 32]
    comisd xmm0, xmm1
    jbe .Lm2
    movsd xmm0, xmm1
.Lm2:
    movsd xmm1, [rdi + 32]
    comisd xmm0, xmm1
    jbe .Lm3
    movsd xmm0, xmm1
.Lm3:
    movsd xmm1, [r15 + O_TINY]
    comisd xmm0, xmm1
    jae .Lriemann_normal
    xorpd xmm0, xmm0
    movsd [r15 + O_F5 + 0], xmm0
    movsd [r15 + O_F5 + 8], xmm0
    movsd [r15 + O_F5 + 16], xmm0
    movsd [r15 + O_F5 + 24], xmm0
    movsd [r15 + O_F5 + 32], xmm0
    jmp .Lriemann_done

.Lriemann_normal:
    movsd xmm0, [rsi + 40]
    mulsd xmm0, [rsi + 32]
    divsd xmm0, [rsi + 0]
    sqrtsd xmm0, xmm0
    movsd [r15 + O_T0], xmm0

    movsd xmm0, [rdi + 40]
    mulsd xmm0, [rdi + 32]
    divsd xmm0, [rdi + 0]
    sqrtsd xmm0, xmm0
    movsd [r15 + O_T1], xmm0

    movsd xmm0, [rsi + 8]
    subsd xmm0, [r15 + O_T0]
    movsd xmm1, [rdi + 8]
    subsd xmm1, [r15 + O_T1]
    comisd xmm0, xmm1
    jbe .Lsl_ok
    movsd xmm0, xmm1
.Lsl_ok:
    movsd [r15 + O_SL], xmm0

    movsd xmm0, [rsi + 8]
    addsd xmm0, [r15 + O_T0]
    movsd xmm1, [rdi + 8]
    addsd xmm1, [r15 + O_T1]
    comisd xmm0, xmm1
    jae .Lsr_ok
    movsd xmm0, xmm1
.Lsr_ok:
    movsd [r15 + O_SR], xmm0

    lea rax, [r15 + O_UL]
    movsd xmm0, [rsi + 0]
    movsd [rax + 0], xmm0
    movsd xmm1, [rsi + 8]
    movsd xmm2, xmm0
    mulsd xmm2, xmm1
    movsd [rax + 8], xmm2
    movsd xmm3, [rsi + 16]
    movsd xmm4, xmm0
    mulsd xmm4, xmm3
    movsd [rax + 16], xmm4
    movsd xmm5, [rsi + 24]
    movsd xmm6, xmm0
    mulsd xmm6, xmm5
    movsd [rax + 24], xmm6
    movsd xmm1, [rsi + 8]
    mulsd xmm1, xmm1
    movsd xmm2, [rsi + 16]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    movsd xmm2, [rsi + 24]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    mulsd xmm1, xmm0
    mulsd xmm1, [rip + .Lc_half]
    addsd xmm1, [rsi + 48]
    movsd [rax + 32], xmm1

    lea rax, [r15 + O_UR]
    movsd xmm0, [rdi + 0]
    movsd [rax + 0], xmm0
    movsd xmm1, [rdi + 8]
    movsd xmm2, xmm0
    mulsd xmm2, xmm1
    movsd [rax + 8], xmm2
    movsd xmm3, [rdi + 16]
    movsd xmm4, xmm0
    mulsd xmm4, xmm3
    movsd [rax + 16], xmm4
    movsd xmm5, [rdi + 24]
    movsd xmm6, xmm0
    mulsd xmm6, xmm5
    movsd [rax + 24], xmm6
    movsd xmm1, [rdi + 8]
    mulsd xmm1, xmm1
    movsd xmm2, [rdi + 16]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    movsd xmm2, [rdi + 24]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    mulsd xmm1, xmm0
    mulsd xmm1, [rip + .Lc_half]
    addsd xmm1, [rdi + 48]
    movsd [rax + 32], xmm1

    movsd xmm0, [rsi + 8]
    lea rax, [r15 + O_UL]
    lea rbx, [r15 + O_FL]
    movsd xmm1, [rax + 0]
    mulsd xmm1, xmm0
    movsd [rbx + 0], xmm1
    movsd xmm1, [rax + 8]
    mulsd xmm1, xmm0
    addsd xmm1, [rsi + 32]
    movsd [rbx + 8], xmm1
    movsd xmm1, [rax + 16]
    mulsd xmm1, xmm0
    movsd [rbx + 16], xmm1
    movsd xmm1, [rax + 24]
    mulsd xmm1, xmm0
    movsd [rbx + 24], xmm1
    movsd xmm1, [rax + 32]
    addsd xmm1, [rsi + 32]
    mulsd xmm1, xmm0
    movsd [rbx + 32], xmm1

    movsd xmm0, [rdi + 8]
    lea rax, [r15 + O_UR]
    lea rbx, [r15 + O_FR]
    movsd xmm1, [rax + 0]
    mulsd xmm1, xmm0
    movsd [rbx + 0], xmm1
    movsd xmm1, [rax + 8]
    mulsd xmm1, xmm0
    addsd xmm1, [rdi + 32]
    movsd [rbx + 8], xmm1
    movsd xmm1, [rax + 16]
    mulsd xmm1, xmm0
    movsd [rbx + 16], xmm1
    movsd xmm1, [rax + 24]
    mulsd xmm1, xmm0
    movsd [rbx + 24], xmm1
    movsd xmm1, [rax + 32]
    addsd xmm1, [rdi + 32]
    mulsd xmm1, xmm0
    movsd [rbx + 32], xmm1

    mov r8, [r15 + O_HLLFLAG]
    test r8, r8
    jz .Lnot_hll

    movsd xmm0, [r15 + O_SL]
    movsd xmm1, [rip + .Lc_0]
    comisd xmm0, xmm1
    ja .Lhll_fl
    movsd xmm0, [r15 + O_SR]
    comisd xmm0, xmm1
    jb .Lhll_fr
    xor r14, r14
.Lhll_mix_loop:
    cmp r14, 5
    jge .Lriemann_done
    movsd xmm0, [r15 + O_SR]
    lea rax, [r15 + O_FL]
    movsd xmm1, [rax + r14*8]
    mulsd xmm1, xmm0
    movsd xmm2, [r15 + O_SL]
    lea rax, [r15 + O_FR]
    movsd xmm3, [rax + r14*8]
    mulsd xmm3, xmm2
    subsd xmm1, xmm3
    movsd xmm2, [r15 + O_SR]
    mulsd xmm2, [r15 + O_SL]
    lea rax, [r15 + O_UR]
    movsd xmm3, [rax + r14*8]
    lea rax, [r15 + O_UL]
    movsd xmm4, [rax + r14*8]
    subsd xmm3, xmm4
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    movsd xmm0, [r15 + O_SR]
    subsd xmm0, [r15 + O_SL]
    divsd xmm1, xmm0
    lea rax, [r15 + O_F5]
    movsd [rax + r14*8], xmm1
    inc r14
    jmp .Lhll_mix_loop

.Lhll_fl:
    xor r14, r14
.Lhll_fl_loop:
    cmp r14, 5
    jge .Lriemann_done
    lea rax, [r15 + O_FL]
    movsd xmm0, [rax + r14*8]
    lea rax, [r15 + O_F5]
    movsd [rax + r14*8], xmm0
    inc r14
    jmp .Lhll_fl_loop

.Lhll_fr:
    xor r14, r14
.Lhll_fr_loop:
    cmp r14, 5
    jge .Lriemann_done
    lea rax, [r15 + O_FR]
    movsd xmm0, [rax + r14*8]
    lea rax, [r15 + O_F5]
    movsd [rax + r14*8], xmm0
    inc r14
    jmp .Lhll_fr_loop

.Lnot_hll:
    movsd xmm0, [r15 + O_SL]
    movsd xmm1, [rip + .Lc_0]
    comisd xmm0, xmm1
    jb .Lnh_check_sr
    xor r14, r14
.Lnh_fl_loop:
    cmp r14, 5
    jge .Lriemann_done
    lea rax, [r15 + O_FL]
    movsd xmm0, [rax + r14*8]
    lea rax, [r15 + O_F5]
    movsd [rax + r14*8], xmm0
    inc r14
    jmp .Lnh_fl_loop

.Lnh_check_sr:
    movsd xmm0, [r15 + O_SR]
    comisd xmm0, xmm1
    jae .Lnh_star
    xor r14, r14
.Lnh_fr_loop:
    cmp r14, 5
    jge .Lriemann_done
    lea rax, [r15 + O_FR]
    movsd xmm0, [rax + r14*8]
    lea rax, [r15 + O_F5]
    movsd [rax + r14*8], xmm0
    inc r14
    jmp .Lnh_fr_loop

.Lnh_star:
    movsd xmm0, [r15 + O_SL]
    subsd xmm0, [rsi + 8]
    mulsd xmm0, [rsi + 0]
    movsd [r15 + O_T0], xmm0

    movsd xmm0, [r15 + O_SR]
    subsd xmm0, [rdi + 8]
    mulsd xmm0, [rdi + 0]
    movsd [r15 + O_T1], xmm0

    movsd xmm0, [r15 + O_T1]
    mulsd xmm0, [rdi + 8]
    movsd xmm1, [r15 + O_T0]
    mulsd xmm1, [rsi + 8]
    subsd xmm0, xmm1
    addsd xmm0, [rsi + 32]
    subsd xmm0, [rdi + 32]
    movsd xmm1, [r15 + O_T1]
    subsd xmm1, [r15 + O_T0]
    divsd xmm0, xmm1
    movsd [r15 + O_T2], xmm0

    movsd xmm0, [r15 + O_T2]
    subsd xmm0, [rsi + 8]
    mulsd xmm0, [r15 + O_T0]
    addsd xmm0, [rsi + 32]
    movsd [r15 + O_T3], xmm0

    movsd xmm0, [r15 + O_T2]
    movsd xmm1, [rip + .Lc_0]
    comisd xmm0, xmm1
    jb .Lnh_rstar

    movsd xmm0, [r15 + O_SL]
    subsd xmm0, [rsi + 8]
    movsd [r15 + O_T0], xmm0
    movsd xmm1, [r15 + O_SL]
    subsd xmm1, [r15 + O_T2]
    movsd [r15 + O_T1], xmm1

    lea rax, [r15 + O_US]
    lea rbx, [r15 + O_UL]
    movsd xmm0, [rsi + 0]
    mulsd xmm0, [r15 + O_T0]
    divsd xmm0, [r15 + O_T1]
    movsd [rax + 0], xmm0
    movsd xmm1, [rbx + 16]
    mulsd xmm1, [r15 + O_T0]
    divsd xmm1, [r15 + O_T1]
    movsd [rax + 16], xmm1
    movsd xmm2, [rbx + 24]
    mulsd xmm2, [r15 + O_T0]
    divsd xmm2, [r15 + O_T1]
    movsd [rax + 24], xmm2
    movsd xmm3, xmm0
    mulsd xmm3, [r15 + O_T2]
    movsd [rax + 8], xmm3
    movsd xmm4, [rbx + 32]
    mulsd xmm4, [r15 + O_T0]
    movsd xmm5, [r15 + O_T3]
    mulsd xmm5, [r15 + O_T2]
    addsd xmm4, xmm5
    movsd xmm5, [rsi + 32]
    mulsd xmm5, [rsi + 8]
    subsd xmm4, xmm5
    divsd xmm4, [r15 + O_T1]
    movsd [rax + 32], xmm4

    xor r14, r14
.Lnh_lstar_loop:
    cmp r14, 5
    jge .Lriemann_done
    lea rax, [r15 + O_US]
    movsd xmm0, [rax + r14*8]
    lea rax, [r15 + O_UL]
    movsd xmm1, [rax + r14*8]
    subsd xmm0, xmm1
    mulsd xmm0, [r15 + O_SL]
    lea rax, [r15 + O_FL]
    movsd xmm1, [rax + r14*8]
    addsd xmm0, xmm1
    lea rax, [r15 + O_F5]
    movsd [rax + r14*8], xmm0
    inc r14
    jmp .Lnh_lstar_loop

.Lnh_rstar:
    movsd xmm0, [r15 + O_SR]
    subsd xmm0, [rdi + 8]
    movsd [r15 + O_T0], xmm0
    movsd xmm1, [r15 + O_SR]
    subsd xmm1, [r15 + O_T2]
    movsd [r15 + O_T1], xmm1

    lea rax, [r15 + O_US]
    lea rbx, [r15 + O_UR]
    movsd xmm0, [rdi + 0]
    mulsd xmm0, [r15 + O_T0]
    divsd xmm0, [r15 + O_T1]
    movsd [rax + 0], xmm0
    movsd xmm1, [rbx + 16]
    mulsd xmm1, [r15 + O_T0]
    divsd xmm1, [r15 + O_T1]
    movsd [rax + 16], xmm1
    movsd xmm2, [rbx + 24]
    mulsd xmm2, [r15 + O_T0]
    divsd xmm2, [r15 + O_T1]
    movsd [rax + 24], xmm2
    movsd xmm3, xmm0
    mulsd xmm3, [r15 + O_T2]
    movsd [rax + 8], xmm3
    movsd xmm4, [rbx + 32]
    mulsd xmm4, [r15 + O_T0]
    movsd xmm5, [r15 + O_T3]
    mulsd xmm5, [r15 + O_T2]
    addsd xmm4, xmm5
    movsd xmm5, [rdi + 32]
    mulsd xmm5, [rdi + 8]
    subsd xmm4, xmm5
    divsd xmm4, [r15 + O_T1]
    movsd [rax + 32], xmm4

    xor r14, r14
.Lnh_rstar_loop:
    cmp r14, 5
    jge .Lriemann_done
    lea rax, [r15 + O_US]
    movsd xmm0, [rax + r14*8]
    lea rax, [r15 + O_UR]
    movsd xmm1, [rax + r14*8]
    subsd xmm0, xmm1
    mulsd xmm0, [r15 + O_SR]
    lea rax, [r15 + O_FR]
    movsd xmm1, [rax + r14*8]
    addsd xmm0, xmm1
    lea rax, [r15 + O_F5]
    movsd [rax + r14*8], xmm0
    inc r14
    jmp .Lnh_rstar_loop

.Lriemann_done:
    mov rax, [r15 + O_FLUX]
    mov rcx, r12
    imul rcx, rcx, 5
    lea rax, [rax + rcx*8]
    xor r14, r14
.Lwrite_flux_loop:
    cmp r14, 5
    jge .Lwrite_flux_done
    lea rbx, [r15 + O_F5]
    movsd xmm0, [rbx + r14*8]
    movsd [rax + r14*8], xmm0
    inc r14
    jmp .Lwrite_flux_loop
.Lwrite_flux_done:

    movsd xmm0, [r15 + O_CVISC]
    xorpd xmm1, xmm1
    comisd xmm0, xmm1
    je .Lskip_visc

    lea rbx, [r12 + 2]
    imul rbx, rbx, 56
    lea r9, [r13 + rbx]
    lea rbx, [r12 + 3]
    imul rbx, rbx, 56
    lea r10, [r13 + rbx]

    movsd xmm0, [r9 + 8]
    movsd xmm1, [r10 + 8]
    subsd xmm0, xmm1
    movsd xmm1, [rip + .Lc_0]
    comisd xmm0, xmm1
    ja .Lvisc_dpos
    movsd xmm0, [rip + .Lc_0]
.Lvisc_dpos:
    mulsd xmm0, [r15 + O_CVISC]
    movsd [r15 + O_T0], xmm0

    lea rax, [r15 + O_UA]
    movsd xmm0, [r9 + 0]
    movsd [rax + 0], xmm0
    movsd xmm1, [r9 + 8]
    movsd xmm2, xmm0
    mulsd xmm2, xmm1
    movsd [rax + 8], xmm2
    movsd xmm3, [r9 + 16]
    movsd xmm4, xmm0
    mulsd xmm4, xmm3
    movsd [rax + 16], xmm4
    movsd xmm5, [r9 + 24]
    movsd xmm6, xmm0
    mulsd xmm6, xmm5
    movsd [rax + 24], xmm6
    movsd xmm1, [r9 + 8]
    mulsd xmm1, xmm1
    movsd xmm2, [r9 + 16]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    movsd xmm2, [r9 + 24]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    mulsd xmm1, xmm0
    mulsd xmm1, [rip + .Lc_half]
    addsd xmm1, [r9 + 48]
    movsd [rax + 32], xmm1

    lea rax, [r15 + O_UB]
    movsd xmm0, [r10 + 0]
    movsd [rax + 0], xmm0
    movsd xmm1, [r10 + 8]
    movsd xmm2, xmm0
    mulsd xmm2, xmm1
    movsd [rax + 8], xmm2
    movsd xmm3, [r10 + 16]
    movsd xmm4, xmm0
    mulsd xmm4, xmm3
    movsd [rax + 16], xmm4
    movsd xmm5, [r10 + 24]
    movsd xmm6, xmm0
    mulsd xmm6, xmm5
    movsd [rax + 24], xmm6
    movsd xmm1, [r10 + 8]
    mulsd xmm1, xmm1
    movsd xmm2, [r10 + 16]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    movsd xmm2, [r10 + 24]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    mulsd xmm1, xmm0
    mulsd xmm1, [rip + .Lc_half]
    addsd xmm1, [r10 + 48]
    movsd [rax + 32], xmm1

    mov rax, [r15 + O_FLUX]
    mov rcx, r12
    imul rcx, rcx, 5
    lea rax, [rax + rcx*8]
    xor r14, r14
.Lvisc_loop:
    cmp r14, 5
    jge .Lskip_visc
    lea rbx, [r15 + O_UA]
    movsd xmm0, [rbx + r14*8]
    lea rbx, [r15 + O_UB]
    movsd xmm1, [rbx + r14*8]
    subsd xmm0, xmm1
    mulsd xmm0, [r15 + O_T0]
    movsd xmm1, [rax + r14*8]
    addsd xmm0, xmm1
    movsd [rax + r14*8], xmm0
    inc r14
    jmp .Lvisc_loop

.Lskip_visc:
.Lskip_face:

    xor r14, r14
.Lcopy_prevp_loop:
    cmp r14, 7
    jge .Lcopy_prevp_done
    lea rax, [r15 + O_QP]
    movsd xmm0, [rax + r14*8]
    lea rax, [r15 + O_PREVP]
    movsd [rax + r14*8], xmm0
    inc r14
    jmp .Lcopy_prevp_loop
.Lcopy_prevp_done:

    mov rax, [r15 + O_C]
    inc rax
    mov [r15 + O_C], rax
    jmp .Louter_loop

.Louter_done:
    add rsp, FRAME_SIZE + 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.size ni_faceflux, . - ni_faceflux
