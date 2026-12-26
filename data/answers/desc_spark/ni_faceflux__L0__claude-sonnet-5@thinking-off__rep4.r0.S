/* call-id: 395438 */
.text
.globl ni_faceflux
.type ni_faceflux,@function

.set O_N,          0
.set O_Q,          8
.set O_SHOCK,       16
.set O_HYBRID,      24
.set O_TINY,        32
.set O_SMALLDENS,   40
.set O_SMALLPRES,   48
.set O_CVISC,       56
.set O_FLUX,        64
.set O_C,           72
.set O_F,           80        /* flattening scalar */
.set O_PREVP,       88        /* 7 doubles */
.set O_QM,          144
.set O_QP,          200
.set O_S0,          256
.set O_S1,          264
.set O_S2,          272
.set O_S3,          280
.set O_S4,          288
.set O_CP1,         296
.set O_CP2,         304
.set O_CP3,         312
.set O_CM1,         320
.set O_CM2,         328
.set O_CM3,         336
.set O_B1,          344
.set O_B2,          352
.set O_B3,          360
.set O_TAU,         368
.set O_W1,          376
.set O_W2,          384
.set O_W3,          392
.set O_SUM,         400
.set O_UP,          408
.set O_UM,          416
.set O_UL,          424   /* 5 doubles */
.set O_UR,          464
.set O_FL,          504
.set O_FR,          544
.set O_US,          584
.set O_UA,          624
.set O_UB,          664
.set O_F5,          704   /* local 5-flux accumulator */
.set O_T0,          744
.set O_T1,          752
.set O_T2,          760
.set O_T3,          768
.set O_SL,          776
.set O_SR,          784
.set O_PL,          792   /* pointer to L array (prevp) */
.set O_PR,          800   /* pointer to R array (qm) */
.set O_HLLFLAG,     808
.set FRAME_SIZE,    864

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

/*
 * Register usage conventions through the big loop body:
 *   r15 = frame base pointer (our locals)
 *   r13 = q pointer (constant across whole function, reloaded as needed)
 *   r12 = c (current cell index), kept live during reconstruct/flatten
 *   rbx, rax, rdx, rcx, r8-r11, r14 = scratch
 * All doubles are shuttled through memory (O_* slots) to avoid xmm
 * register allocation bugs; correctness over speed.
 */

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
    /* dp = fabs(Q(c+1,PRES) - Q(c-1,PRES)) */
    lea rbx, [r12 + 4]
    imul rbx, rbx, 56
    movsd xmm0, [r13 + rbx + 32]
    lea rbx, [r12 + 2]
    imul rbx, rbx, 56
    movsd xmm1, [r13 + rbx + 32]
    subsd xmm0, xmm1
    movdqa xmm2, [rip + .Lmaskabs]
    andpd xmm0, xmm2
    movsd [r15 + O_T0], xmm0        /* dp */

    /* dp2 = fabs(Q(c+2,PRES) - Q(c-2,PRES)) */
    lea rbx, [r12 + 5]
    imul rbx, rbx, 56
    movsd xmm0, [r13 + rbx + 32]
    lea rbx, [r12 + 1]
    imul rbx, rbx, 56
    movsd xmm1, [r13 + rbx + 32]
    subsd xmm0, xmm1
    andpd xmm0, xmm2
    movsd [r15 + O_T1], xmm0        /* dp2 */

    /* b = dp / max(dp2, 1e-99) */
    movsd xmm0, [r15 + O_T1]
    movsd xmm1, [rip + .Lc_tiny99]
    comisd xmm0, xmm1
    ja .Lfl_keepdp2
    movsd xmm0, xmm1
.Lfl_keepdp2:
    movsd xmm1, [r15 + O_T0]
    divsd xmm1, xmm0
    movsd [r15 + O_T2], xmm1        /* b */

    /* z = dp / (Q(c,GAMC) * Q(c,PRES)) */
    lea rbx, [r12 + 3]
    imul rbx, rbx, 56
    movsd xmm0, [r13 + rbx + 40]
    movsd xmm1, [r13 + rbx + 32]
    mulsd xmm0, xmm1
    movsd xmm1, [r15 + O_T0]
    divsd xmm1, xmm0
    movsd [r15 + O_T3], xmm1        /* z */

    /* a = clamp((0.85-b)/0.10, 0, 1) */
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
    movsd [r15 + O_T0], xmm0        /* a */

    /* f = 1.0 */
    movsd xmm0, [rip + .Lc_1]
    movsd [r15 + O_F], xmm0

    /* if Q(c+1,VELX) < Q(c,VELX) */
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
    /* f = max(a, fz) */
    movsd xmm1, [r15 + O_T0]
    comisd xmm0, xmm1
    jbe .Lfl_f_is_a
    movsd [r15 + O_F], xmm0
    jmp .Lfl_after
.Lfl_f_is_a:
    movsd [r15 + O_F], xmm1
.Lfl_after:
.Lfl_skip_fz:
    /* f = min(f, 1.0) */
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

    /* cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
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

    /* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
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

    /* cp3 = (2*s2 + 5*s3 - s4)/6 */
    movsd xmm0, [r15 + O_S2]
    mulsd xmm0, [rip + .Lc_2]
    movsd xmm1, [r15 + O_S3]
    mulsd xmm1, [rip + .Lc_5]
    addsd xmm0, xmm1
    movsd xmm1, [r15 + O_S4]
    subsd xmm0, xmm1
    mulsd xmm0, [rip + .Lc_sixth]
    movsd [r15 + O_CP3], xmm0

    /* cm1 = (-s0 + 5*s1 + 2*s2)/6 */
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

    /* cm2 = (2*s1 + 5*s2 - s3)/6 */
    movsd xmm0, [r15 + O_S1]
    mulsd xmm0, [rip + .Lc_2]
    movsd xmm1, [r15 + O_S2]
    mulsd xmm1, [rip + .Lc_5]
    addsd xmm0, xmm1
    movsd xmm1, [r15 + O_S3]
    subsd xmm0, xmm1
    mulsd xmm0, [rip + .Lc_sixth]
    movsd [r15 + O_CM2], xmm0

    /* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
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

    /* b1: t = s0-2*s1+s2; u = s0-4*s1+3*s2 */
    movsd xmm0, [r15 + O_S0]
    movsd xmm1, [r15 + O_S1]
    mulsd xmm1, [rip + .Lc_2]
    subsd xmm0, xmm1
    movsd xmm1, [r15 + O_S2]
    addsd xmm0, xmm1               /* t */
    movsd xmm2, xmm0
    mulsd xmm2, xmm2
    mulsd xmm2, [rip + .Lc_13_12]  /* 13/12 * t^2 */

    movsd xmm0, [r15 + O_S0]
    movsd xmm1, [r15 + O_S1]
    mulsd xmm1, [rip + .Lc_4]
    subsd xmm0, xmm1
    movsd xmm1, [r15 + O_S2]
    mulsd xmm1, [rip + .Lc_3]
    addsd xmm0, xmm1               /* u */
    mulsd xmm0, xmm0
    mulsd xmm0, [rip + .Lc_quarter]
    addsd xmm2, xmm0
    movsd [r15 + O_B1], xmm2

    /* b2: t = s1-2*s2+s3; u = s1 - s3 */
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

    /* b3: t = s2-2*s3+s4; u = 3*s2-4*s3+s4 */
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

    /* tau = fabs(b1 - b3) */
    movsd xmm0, [r15 + O_B1]
    movsd xmm1, [r15 + O_B3]
    subsd xmm0, xmm1
    movdqa xmm2, [rip + .Lmaskabs]
    andpd xmm0, xmm2
    movsd [r15 + O_TAU], xmm0

    /* b1 = 1 + tau/(b1+1e-36); same for b2,b3 */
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

    /* up weights */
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

    /* um weights */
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

    /* um = f*um + (1-f)*s2 ; up = f*up + (1-f)*s2 */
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

    /* if (up-s2)*(s2-um) <= 0: um = up = s2 */
    movsd xmm0, [r15 + O_UP]
    movsd xmm1, [r15 + O_S2]
    movsd xmm2, xmm0
    subsd xmm2, xmm1              /* up - s2 */
    movsd xmm3, xmm1
    movsd xmm4, [r15 + O_UM]
    subsd xmm3, xmm4               /* s2 - um */
    mulsd xmm2, xmm3
    movsd xmm3, [rip + .Lc_0]
    comisd xmm2, xmm3
    ja .Lrec_nomono
    movsd [r15 + O_UM], xmm1
    movsd [r15 + O_UP], xmm1
.Lrec_nomono:

    /* qm[v] = um ; qp[v] = up */
    lea rax, [r15 + O_QM]
    movsd xmm0, [r15 + O_UM]
    movsd [rax + r14*8], xmm0
    lea rax, [r15 + O_QP]
    movsd xmm0, [r15 + O_UP]
    movsd [rax + r14*8], xmm0

    inc r14
    jmp .Lrec_loop

.Lrec_done:
    /* clamp qm/qp DENS(0) and PRES(4) to smalldens/smallpres */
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

    /* ============ if (c >= 0): do riemann and viscosity, write flux ============ */
    cmp r12, 0
    jl .Lskip_face

    /* determine hll flag: hybrid && (shock[c] || shock[c+1]) */
    xor r8, r8
    mov rcx, [r15 + O_HYBRID]
    test rcx, rcx
    jz .Lhll_zero
    mov rdx, [r15 + O_SHOCK]
    /* shock has n+2 elements, shock[i+1] for cell i; array index for cell c is c+1 */
    mov rax, r12
    inc rax
    mov rbx, [rdx + rax*8]
    mov rax, r12
    mov rcx, [rdx + rax*8 + 8]   /* shock[c+2] corresponds to cell c+1 */
    or rbx, rcx
    jz .Lhll_zero
    mov r8, 1
.Lhll_zero:
    mov [r15 + O_HLLFLAG], r8

    /* L = prevp, R = qm */
    lea rax, [r15 + O_PREVP]
    mov [r15 + O_PL], rax
    lea rax, [r15 + O_QM]
    mov [r15 + O_PR], rax

    /* ---- riemann(L, R, hll, tiny, F) producing F at O_F5 ---- */
    mov rsi, [r15 + O_PL]
    mov rdi, [r15 + O_PR]

    /* m = min(L.DENS, R.DENS, L.PRES, R.PRES) */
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
    /* F = 0 */
    xorpd xmm0, xmm0
    movsd [r15 + O_F5 + 0], xmm0
    movsd [r15 + O_F5 + 8], xmm0
    movsd [r15 + O_F5 + 16], xmm0
    movsd [r15 + O_F5 + 24], xmm0
    movsd [r15 + O_F5 + 32], xmm0
    jmp .Lriemann_done

.Lriemann_normal:
    /* al = sqrt(L.GAMC*L.PRES/L.DENS) ; ar similarly */
    movsd xmm0, [rsi + 40]
    mulsd xmm0, [rsi + 32]
    divsd xmm0, [rsi + 0]
    sqrtsd xmm0, xmm0
    movsd [r15 + O_T0], xmm0      /* al */

    movsd xmm0, [rdi + 40]
    mulsd xmm0, [rdi + 32]
    divsd xmm0, [rdi + 0]
    sqrtsd xmm0, xmm0
    movsd [r15 + O_T1], xmm0      /* ar */

    /* sl = min(L.VELX-al, R.VELX-ar) */
    movsd xmm0, [rsi + 8]
    subsd xmm0, [r15 + O_T0]
    movsd xmm1, [rdi + 8]
    subsd xmm1, [r15 + O_T1]
    comisd xmm0, xmm1
    jbe .Lsl_ok
    movsd xmm0, xmm1
.Lsl_ok:
    movsd [r15 + O_SL], xmm0

    /* sr = max(L.VELX+al, R.VELX+ar) */
    movsd xmm0, [rsi + 8]
    addsd xmm0, [r15 + O_T0]
    movsd xmm1, [rdi + 8]
    addsd xmm1, [r15 + O_T1]
    comisd xmm0, xmm1
    jae .Lsr_ok
    movsd xmm0, xmm1
.Lsr_ok:
    movsd [r15 + O_SR], xmm0

    /* ul = cons(L) ; ur = cons(R) */
    lea rax, [r15 + O_UL]
    /* cons: u0=DENS; u1=DENS*VELX; u2=DENS*VELY; u3=DENS*VELZ;
       u4=0.5*DENS*(vx^2+vy^2+vz^2)+RHOE */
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

    /* fl = phys(L, ul) ; fr = phys(R, ur) */
    movsd xmm0, [rsi + 8]           /* un = L.VELX */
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

    /* HLL branch */
    movsd xmm0, [r15 + O_SL]
    movsd xmm1, [rip + .Lc_0]
    comisd xmm0, xmm1
    ja .Lhll_fl
    movsd xmm0, [r15 + O_SR]
    comisd xmm0, xmm1
    jb .Lhll_fr
    /* mixed */
    xor r14, r14
.Lhll_mix_loop:
    cmp r14, 5
    jge .Lriemann_done
    movsd xmm0, [r15 + O_SR]
    movsd xmm1, [r15 + O_FL + 0]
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
    /* sl >= 0: F = fl */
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
    /* lm = L.DENS*(sl - L.VELX) ; rm = R.DENS*(sr - R.VELX) */
    movsd xmm0, [r15 + O_SL]
    subsd xmm0, [rsi + 8]
    mulsd xmm0, [rsi + 0]
    movsd [r15 + O_T0], xmm0        /* lm */

    movsd xmm0, [r15 + O_SR]
    subsd xmm0, [rdi + 8]
    mulsd xmm0, [rdi + 0]
    movsd [r15 + O_T1], xmm0        /* rm */

    /* contact = (rm*R.VELX - lm*L.VELX + L.PRES - R.PRES)/(rm-lm) */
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
    movsd [r15 + O_T2], xmm0         /* contact */

    /* pstar = lm*(contact - L.VELX) + L.PRES */
    movsd xmm0, [r15 + O_T2]
    subsd xmm0, [rsi + 8]
    mulsd xmm0, [r15 + O_T0]
    addsd xmm0, [rsi + 32]
    movsd [r15 + O_T3], xmm0         /* pstar */

    movsd xmm0, [r15 + O_T2]
    movsd xmm1, [rip + .Lc_0]
    comisd xmm0, xmm1
    jb .Lnh_rstar

    /* star(L, ul, sl, contact, pstar, us); F = fl + sl*(us-ul) */
    /* us[0] = L.DENS*numer/denom; numer=bound-un=sl-L.VELX; denom=sl-contact */
    movsd xmm0, [r15 + O_SL]
    subsd xmm0, [rsi + 8]
    movsd [r15 + O_T0], xmm0        /* numer (reuse T0, lm no longer needed) */
    movsd xmm1, [r15 + O_SL]
    subsd xmm1, [r15 + O_T2]
    movsd [r15 + O_T1], xmm1        /* denom */

    lea rax, [r15 + O_US]
    lea rbx, [r15 + O_UL]
    movsd xmm0, [rsi + 0]
    mulsd xmm0, [r15 + O_T0]
    divsd xmm0, [r15 + O_T1]
    movsd [rax + 0], xmm0            /* us0 */
    movsd xmm1, [rbx + 16]
    mulsd xmm1, [r15 + O_T0]
    divsd xmm1, [r15 + O_T1]
    movsd [rax + 16], xmm1           /* us2 */
    movsd xmm2, [rbx + 24]
    mulsd xmm2, [r15 + O_T0]
    divsd xmm2, [r15 + O_T1]
    movsd [rax + 24], xmm2           /* us3 */
    movsd xmm3, xmm0
    mulsd xmm3, [r15 + O_T2]
    movsd [rax + 8], xmm3            /* us1 = us0*contact */
    /* us4 = (ul4*numer + pstar*contact - L.PRES*L.VELX)/denom */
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

    /* F = fl + sl*(us - ul) */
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
    /* write F to flux output */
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

    /* ---- viscosity, if cvisc != 0 ---- */
    movsd xmm0, [r15 + O_CVISC]
    xorpd xmm1, xmm1
    comisd xmm0, xmm1
    je .Lskip_visc

    /* a = &Q(c-1,0), b = &Q(c,0) */
    lea rbx, [r12 + 2]
    imul rbx, rbx, 56
    lea r9, [r13 + rbx]          /* a pointer */
    lea rbx, [r12 + 3]
    imul rbx, rbx, 56
    lea r10, [r13 + rbx]         /* b pointer */

    movsd xmm0, [r9 + 8]
    movsd xmm1, [r10 + 8]
    subsd xmm0, xmm1             /* d */
    movsd xmm1, [rip + .Lc_0]
    comisd xmm0, xmm1
    ja .Lvisc_dpos
    movsd xmm0, [rip + .Lc_0]
.Lvisc_dpos:
    mulsd xmm0, [r15 + O_CVISC]  /* nu */
    movsd [r15 + O_T0], xmm0

    /* ua = cons(a), ub = cons(b) */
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

    /* prevp = qp */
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
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.size ni_faceflux, . - ni_faceflux
