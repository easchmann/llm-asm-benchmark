/* call-id: 407115 */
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
.equ O_L,          816
.equ O_R,          824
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

/* DENS=0 VELX=1 VELY=2 VELZ=3 PRES=4 GAMC=5 RHOE=6 ; each state struct is 7 doubles */

ni_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $(FRAME_SIZE + 32), %rsp
    lea 31(%rsp), %r15
    and $-32, %r15

    movq %rdi, O_N(%r15)
    movq %rsi, O_Q(%r15)
    movq %rdx, O_SHOCK(%r15)
    movq %rcx, O_HYBRID(%r15)
    movsd %xmm0, O_TINY(%r15)
    movsd %xmm1, O_SMALLDENS(%r15)
    movsd %xmm2, O_SMALLPRES(%r15)
    movsd %xmm3, O_CVISC(%r15)
    movq %r8, O_FLUX(%r15)

    movq $-1, O_C(%r15)

.Louter_loop:
    movq O_C(%r15), %rax
    cmpq O_N(%r15), %rax
    jg .Louter_done

    movq O_Q(%r15), %r13
    movq %rax, %r12

    /* ============ flattening ============ */
    /* cell index base = r12 + 3 (G) ; Q(i+k,v) = *(q + 56*(i+3+k) + 8*v) */
    lea 4(%r12), %rbx
    imul $56, %rbx, %rbx
    movsd 32(%r13,%rbx,1), %xmm0
    lea 2(%r12), %rbx
    imul $56, %rbx, %rbx
    movsd 32(%r13,%rbx,1), %xmm1
    subsd %xmm1, %xmm0
    movdqa .Lmaskabs(%rip), %xmm2
    andpd %xmm2, %xmm0
    movsd %xmm0, O_T0(%r15)

    lea 5(%r12), %rbx
    imul $56, %rbx, %rbx
    movsd 32(%r13,%rbx,1), %xmm0
    lea 1(%r12), %rbx
    imul $56, %rbx, %rbx
    movsd 32(%r13,%rbx,1), %xmm1
    subsd %xmm1, %xmm0
    andpd %xmm2, %xmm0
    movsd %xmm0, O_T1(%r15)

    movsd O_T1(%r15), %xmm0
    movsd .Lc_tiny99(%rip), %xmm1
    comisd %xmm1, %xmm0
    ja .Lfl_keepdp2
    movsd %xmm1, %xmm0
.Lfl_keepdp2:
    movsd O_T0(%r15), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, O_T2(%r15)

    lea 3(%r12), %rbx
    imul $56, %rbx, %rbx
    movsd 40(%r13,%rbx,1), %xmm0
    movsd 32(%r13,%rbx,1), %xmm1
    mulsd %xmm1, %xmm0
    movsd O_T0(%r15), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, O_T3(%r15)

    movsd .Lc_085(%rip), %xmm0
    movsd O_T2(%r15), %xmm1
    subsd %xmm1, %xmm0
    movsd .Lc_010(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd .Lc_1(%rip), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lfl_a_notgt1
    movsd %xmm1, %xmm0
.Lfl_a_notgt1:
    movsd .Lc_0(%rip), %xmm1
    comisd %xmm1, %xmm0
    jae .Lfl_a_notlt0
    movsd %xmm1, %xmm0
.Lfl_a_notlt0:
    movsd %xmm0, O_T0(%r15)

    movsd .Lc_1(%rip), %xmm0
    movsd %xmm0, O_F(%r15)

    lea 4(%r12), %rbx
    imul $56, %rbx, %rbx
    movsd 8(%r13,%rbx,1), %xmm0
    lea 3(%r12), %rbx
    imul $56, %rbx, %rbx
    movsd 8(%r13,%rbx,1), %xmm1
    comisd %xmm1, %xmm0
    jae .Lfl_skip_fz

    movsd .Lc_075(%rip), %xmm0
    movsd O_T3(%r15), %xmm1
    subsd %xmm1, %xmm0
    movsd .Lc_050(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd .Lc_1(%rip), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lfl_fz_ok
    movsd %xmm1, %xmm0
.Lfl_fz_ok:
    movsd O_T0(%r15), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lfl_f_is_a
    movsd %xmm0, O_F(%r15)
    jmp .Lfl_after
.Lfl_f_is_a:
    movsd %xmm1, O_F(%r15)
.Lfl_after:
.Lfl_skip_fz:
    movsd O_F(%r15), %xmm0
    movsd .Lc_1(%rip), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lflattening_done
    movsd %xmm1, O_F(%r15)
.Lflattening_done:

    /* ============ reconstruct ============ */
    xor %r14, %r14
.Lrec_loop:
    cmp $7, %r14
    jge .Lrec_done

    lea 1(%r12), %rbx
    imul $56, %rbx, %rbx
    lea (%rbx,%r14,8), %rax
    movsd (%r13,%rax,1), %xmm0
    movsd %xmm0, O_S0(%r15)

    lea 2(%r12), %rbx
    imul $56, %rbx, %rbx
    lea (%rbx,%r14,8), %rax
    movsd (%r13,%rax,1), %xmm0
    movsd %xmm0, O_S1(%r15)

    lea 3(%r12), %rbx
    imul $56, %rbx, %rbx
    lea (%rbx,%r14,8), %rax
    movsd (%r13,%rax,1), %xmm0
    movsd %xmm0, O_S2(%r15)

    lea 4(%r12), %rbx
    imul $56, %rbx, %rbx
    lea (%rbx,%r14,8), %rax
    movsd (%r13,%rax,1), %xmm0
    movsd %xmm0, O_S3(%r15)

    lea 5(%r12), %rbx
    imul $56, %rbx, %rbx
    lea (%rbx,%r14,8), %rax
    movsd (%r13,%rax,1), %xmm0
    movsd %xmm0, O_S4(%r15)

    movsd O_S0(%r15), %xmm0
    mulsd .Lc_2(%rip), %xmm0
    movsd O_S1(%r15), %xmm1
    mulsd .Lc_7(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd O_S2(%r15), %xmm1
    mulsd .Lc_11(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd .Lc_sixth(%rip), %xmm0
    movsd %xmm0, O_CP1(%r15)

    movsd O_S1(%r15), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    movsd O_S2(%r15), %xmm0
    mulsd .Lc_5(%rip), %xmm0
    addsd %xmm0, %xmm1
    movsd O_S3(%r15), %xmm0
    mulsd .Lc_2(%rip), %xmm0
    addsd %xmm0, %xmm1
    mulsd .Lc_sixth(%rip), %xmm1
    movsd %xmm1, O_CP2(%r15)

    movsd O_S2(%r15), %xmm0
    mulsd .Lc_2(%rip), %xmm0
    movsd O_S3(%r15), %xmm1
    mulsd .Lc_5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd O_S4(%r15), %xmm1
    subsd %xmm1, %xmm0
    mulsd .Lc_sixth(%rip), %xmm0
    movsd %xmm0, O_CP3(%r15)

    movsd O_S0(%r15), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    movsd O_S1(%r15), %xmm0
    mulsd .Lc_5(%rip), %xmm0
    addsd %xmm0, %xmm1
    movsd O_S2(%r15), %xmm0
    mulsd .Lc_2(%rip), %xmm0
    addsd %xmm0, %xmm1
    mulsd .Lc_sixth(%rip), %xmm1
    movsd %xmm1, O_CM1(%r15)

    movsd O_S1(%r15), %xmm0
    mulsd .Lc_2(%rip), %xmm0
    movsd O_S2(%r15), %xmm1
    mulsd .Lc_5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd O_S3(%r15), %xmm1
    subsd %xmm1, %xmm0
    mulsd .Lc_sixth(%rip), %xmm0
    movsd %xmm0, O_CM2(%r15)

    movsd O_S2(%r15), %xmm0
    mulsd .Lc_11(%rip), %xmm0
    movsd O_S3(%r15), %xmm1
    mulsd .Lc_7(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd O_S4(%r15), %xmm1
    mulsd .Lc_2(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd .Lc_sixth(%rip), %xmm0
    movsd %xmm0, O_CM3(%r15)

    movsd O_S0(%r15), %xmm0
    movsd O_S1(%r15), %xmm1
    mulsd .Lc_2(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd O_S2(%r15), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm2
    mulsd %xmm2, %xmm2
    mulsd .Lc_13_12(%rip), %xmm2

    movsd O_S0(%r15), %xmm0
    movsd O_S1(%r15), %xmm1
    mulsd .Lc_4(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd O_S2(%r15), %xmm1
    mulsd .Lc_3(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm0, %xmm0
    mulsd .Lc_quarter(%rip), %xmm0
    addsd %xmm0, %xmm2
    movsd %xmm2, O_B1(%r15)

    movsd O_S1(%r15), %xmm0
    movsd O_S2(%r15), %xmm1
    mulsd .Lc_2(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd O_S3(%r15), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm2
    mulsd %xmm2, %xmm2
    mulsd .Lc_13_12(%rip), %xmm2

    movsd O_S1(%r15), %xmm0
    movsd O_S3(%r15), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm0, %xmm0
    mulsd .Lc_quarter(%rip), %xmm0
    addsd %xmm0, %xmm2
    movsd %xmm2, O_B2(%r15)

    movsd O_S2(%r15), %xmm0
    movsd O_S3(%r15), %xmm1
    mulsd .Lc_2(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd O_S4(%r15), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm2
    mulsd %xmm2, %xmm2
    mulsd .Lc_13_12(%rip), %xmm2

    movsd O_S2(%r15), %xmm0
    mulsd .Lc_3(%rip), %xmm0
    movsd O_S3(%r15), %xmm1
    mulsd .Lc_4(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd O_S4(%r15), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm0, %xmm0
    mulsd .Lc_quarter(%rip), %xmm0
    addsd %xmm0, %xmm2
    movsd %xmm2, O_B3(%r15)

    movsd O_B1(%r15), %xmm0
    movsd O_B3(%r15), %xmm1
    subsd %xmm1, %xmm0
    movdqa .Lmaskabs(%rip), %xmm2
    andpd %xmm2, %xmm0
    movsd %xmm0, O_TAU(%r15)

    movsd O_B1(%r15), %xmm0
    addsd .Lc_tiny36(%rip), %xmm0
    movsd O_TAU(%r15), %xmm1
    divsd %xmm0, %xmm1
    movsd .Lc_1(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, O_B1(%r15)

    movsd O_B2(%r15), %xmm0
    addsd .Lc_tiny36(%rip), %xmm0
    movsd O_TAU(%r15), %xmm1
    divsd %xmm0, %xmm1
    movsd .Lc_1(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, O_B2(%r15)

    movsd O_B3(%r15), %xmm0
    addsd .Lc_tiny36(%rip), %xmm0
    movsd O_TAU(%r15), %xmm1
    divsd %xmm0, %xmm1
    movsd .Lc_1(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, O_B3(%r15)

    movsd O_B1(%r15), %xmm0
    mulsd .Lc_w1up(%rip), %xmm0
    movsd %xmm0, O_W1(%r15)
    movsd O_B2(%r15), %xmm0
    mulsd .Lc_w2up(%rip), %xmm0
    movsd %xmm0, O_W2(%r15)
    movsd O_B3(%r15), %xmm0
    mulsd .Lc_w3up(%rip), %xmm0
    movsd %xmm0, O_W3(%r15)
    movsd O_W1(%r15), %xmm0
    addsd O_W2(%r15), %xmm0
    addsd O_W3(%r15), %xmm0
    movsd %xmm0, O_SUM(%r15)

    movsd O_W1(%r15), %xmm0
    divsd O_SUM(%r15), %xmm0
    mulsd O_CP1(%r15), %xmm0
    movsd O_W2(%r15), %xmm1
    divsd O_SUM(%r15), %xmm1
    mulsd O_CP2(%r15), %xmm1
    addsd %xmm1, %xmm0
    movsd O_W3(%r15), %xmm1
    divsd O_SUM(%r15), %xmm1
    mulsd O_CP3(%r15), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, O_UP(%r15)

    movsd O_B1(%r15), %xmm0
    mulsd .Lc_w1um(%rip), %xmm0
    movsd %xmm0, O_W1(%r15)
    movsd O_B2(%r15), %xmm0
    mulsd .Lc_w2um(%rip), %xmm0
    movsd %xmm0, O_W2(%r15)
    movsd O_B3(%r15), %xmm0
    mulsd .Lc_w3um(%rip), %xmm0
    movsd %xmm0, O_W3(%r15)
    movsd O_W1(%r15), %xmm0
    addsd O_W2(%r15), %xmm0
    addsd O_W3(%r15), %xmm0
    movsd %xmm0, O_SUM(%r15)

    movsd O_W1(%r15), %xmm0
    divsd O_SUM(%r15), %xmm0
    mulsd O_CM1(%r15), %xmm0
    movsd O_W2(%r15), %xmm1
    divsd O_SUM(%r15), %xmm1
    mulsd O_CM2(%r15), %xmm1
    addsd %xmm1, %xmm0
    movsd O_W3(%r15), %xmm1
    divsd O_SUM(%r15), %xmm1
    mulsd O_CM3(%r15), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, O_UM(%r15)

    movsd O_F(%r15), %xmm0
    movsd O_UM(%r15), %xmm1
    mulsd %xmm0, %xmm1
    movsd .Lc_1(%rip), %xmm2
    subsd %xmm0, %xmm2
    movsd O_S2(%r15), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm1, O_UM(%r15)

    movsd O_F(%r15), %xmm0
    movsd O_UP(%r15), %xmm1
    mulsd %xmm0, %xmm1
    movsd .Lc_1(%rip), %xmm2
    subsd %xmm0, %xmm2
    movsd O_S2(%r15), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm1, O_UP(%r15)

    movsd O_UP(%r15), %xmm0
    movsd O_S2(%r15), %xmm1
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm1, %xmm3
    movsd O_UM(%r15), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    movsd .Lc_0(%rip), %xmm3
    comisd %xmm3, %xmm2
    ja .Lrec_nomono
    movsd %xmm1, O_UM(%r15)
    movsd %xmm1, O_UP(%r15)
.Lrec_nomono:

    lea O_QM(%r15), %rax
    movsd O_UM(%r15), %xmm0
    movsd %xmm0, (%rax,%r14,8)
    lea O_QP(%r15), %rax
    movsd O_UP(%r15), %xmm0
    movsd %xmm0, (%rax,%r14,8)

    inc %r14
    jmp .Lrec_loop

.Lrec_done:
    movsd O_QM+0(%r15), %xmm0
    movsd O_SMALLDENS(%r15), %xmm1
    comisd %xmm1, %xmm0
    jae .Lqm_dens_ok
    movsd %xmm1, O_QM+0(%r15)
.Lqm_dens_ok:
    movsd O_QM+32(%r15), %xmm0
    movsd O_SMALLPRES(%r15), %xmm1
    comisd %xmm1, %xmm0
    jae .Lqm_pres_ok
    movsd %xmm1, O_QM+32(%r15)
.Lqm_pres_ok:
    movsd O_QP+0(%r15), %xmm0
    movsd O_SMALLDENS(%r15), %xmm1
    comisd %xmm1, %xmm0
    jae .Lqp_dens_ok
    movsd %xmm1, O_QP+0(%r15)
.Lqp_dens_ok:
    movsd O_QP+32(%r15), %xmm0
    movsd O_SMALLPRES(%r15), %xmm1
    comisd %xmm1, %xmm0
    jae .Lqp_pres_ok
    movsd %xmm1, O_QP+32(%r15)
.Lqp_pres_ok:

    cmp $0, %r12
    jl .Lskip_face

    /* ---- riemann(prevp, qm, hybrid&&(shock[c]||shock[c+1]), tiny, F) ---- */
    xor %r8, %r8
    movq O_HYBRID(%r15), %rcx
    test %rcx, %rcx
    jz .Lhll_zero
    movq O_SHOCK(%r15), %rdx
    mov %r12, %rax
    /* shock has n+2 elements, shock[i+1] is cell i; index for cell c is c+1 */
    movq 8(%rdx,%rax,8), %rcx    /* shock[(c+1)] via base rdx + 8*(c+1) = rdx+8*c+8 */
    movq 16(%rdx,%rax,8), %rsi   /* shock[(c+2)] = shock for cell c+1 */
    or %rsi, %rcx
    jz .Lhll_zero
    mov $1, %r8
.Lhll_zero:
    movq %r8, O_HLLFLAG(%r15)

    lea O_PREVP(%r15), %rax
    movq %rax, O_L(%r15)
    lea O_QM(%r15), %rax
    movq %rax, O_R(%r15)

    movq O_L(%r15), %rsi
    movq O_R(%r15), %rdi

    movsd (%rsi), %xmm0
    movsd (%rdi), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lm1
    movsd %xmm1, %xmm0
.Lm1:
    movsd 32(%rsi), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lm2
    movsd %xmm1, %xmm0
.Lm2:
    movsd 32(%rdi), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lm3
    movsd %xmm1, %xmm0
.Lm3:
    movsd O_TINY(%r15), %xmm1
    comisd %xmm1, %xmm0
    jae .Lriemann_normal
    xorpd %xmm0, %xmm0
    movsd %xmm0, O_F5+0(%r15)
    movsd %xmm0, O_F5+8(%r15)
    movsd %xmm0, O_F5+16(%r15)
    movsd %xmm0, O_F5+24(%r15)
    movsd %xmm0, O_F5+32(%r15)
    jmp .Lriemann_done

.Lriemann_normal:
    movq O_L(%r15), %rsi
    movq O_R(%r15), %rdi

    movsd 40(%rsi), %xmm0
    mulsd 32(%rsi), %xmm0
    divsd (%rsi), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, O_T0(%r15)

    movsd 40(%rdi), %xmm0
    mulsd 32(%rdi), %xmm0
    divsd (%rdi), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, O_T1(%r15)

    movsd 8(%rsi), %xmm0
    subsd O_T0(%r15), %xmm0
    movsd 8(%rdi), %xmm1
    subsd O_T1(%r15), %xmm1
    comisd %xmm1, %xmm0
    jbe .Lsl_ok
    movsd %xmm1, %xmm0
.Lsl_ok:
    movsd %xmm0, O_SL(%r15)

    movsd 8(%rsi), %xmm0
    addsd O_T0(%r15), %xmm0
    movsd 8(%rdi), %xmm1
    addsd O_T1(%r15), %xmm1
    comisd %xmm1, %xmm0
    jae .Lsr_ok
    movsd %xmm1, %xmm0
.Lsr_ok:
    movsd %xmm0, O_SR(%r15)

    /* cons(L, UL) */
    lea O_UL(%r15), %rax
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rax)
    movsd 8(%rsi), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, 8(%rax)
    movsd 16(%rsi), %xmm3
    movsd %xmm0, %xmm4
    mulsd %xmm3, %xmm4
    movsd %xmm4, 16(%rax)
    movsd 24(%rsi), %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, 24(%rax)
    movsd 8(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd .Lc_half(%rip), %xmm1
    addsd 48(%rsi), %xmm1
    movsd %xmm1, 32(%rax)

    /* cons(R, UR) */
    lea O_UR(%r15), %rax
    movsd (%rdi), %xmm0
    movsd %xmm0, (%rax)
    movsd 8(%rdi), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, 8(%rax)
    movsd 16(%rdi), %xmm3
    movsd %xmm0, %xmm4
    mulsd %xmm3, %xmm4
    movsd %xmm4, 16(%rax)
    movsd 24(%rdi), %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, 24(%rax)
    movsd 8(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rdi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rdi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd .Lc_half(%rip), %xmm1
    addsd 48(%rdi), %xmm1
    movsd %xmm1, 32(%rax)

    /* phys(L, UL, FL) */
    movsd 8(%rsi), %xmm0
    lea O_UL(%r15), %rax
    lea O_FL(%r15), %rbx
    movsd (%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rbx)
    movsd 8(%rax), %xmm1
    mulsd %xmm0, %xmm1
    addsd 32(%rsi), %xmm1
    movsd %xmm1, 8(%rbx)
    movsd 16(%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rbx)
    movsd 24(%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rbx)
    movsd 32(%rax), %xmm1
    addsd 32(%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rbx)

    /* phys(R, UR, FR) */
    movsd 8(%rdi), %xmm0
    lea O_UR(%r15), %rax
    lea O_FR(%r15), %rbx
    movsd (%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rbx)
    movsd 8(%rax), %xmm1
    mulsd %xmm0, %xmm1
    addsd 32(%rdi), %xmm1
    movsd %xmm1, 8(%rbx)
    movsd 16(%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rbx)
    movsd 24(%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rbx)
    movsd 32(%rax), %xmm1
    addsd 32(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rbx)

    movq O_HLLFLAG(%r15), %r8
    test %r8, %r8
    jz .Lnot_hll

    movsd O_SL(%r15), %xmm0
    movsd .Lc_0(%rip), %xmm1
    comisd %xmm1, %xmm0
    ja .Lhll_fl
    movsd O_SR(%r15), %xmm0
    comisd %xmm1, %xmm0
    jb .Lhll_fr
    xor %r14, %r14
.Lhll_mix_loop:
    cmp $5, %r14
    jge .Lriemann_done
    movsd O_SR(%r15), %xmm0
    lea O_FL(%r15), %rax
    movsd (%rax,%r14,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd O_SL(%r15), %xmm2
    lea O_FR(%r15), %rax
    movsd (%rax,%r14,8), %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd O_SR(%r15), %xmm2
    mulsd O_SL(%r15), %xmm2
    lea O_UR(%r15), %rax
    movsd (%rax,%r14,8), %xmm3
    lea O_UL(%r15), %rax
    movsd (%rax,%r14,8), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd O_SR(%r15), %xmm0
    subsd O_SL(%r15), %xmm0
    divsd %xmm0, %xmm1
    lea O_F5(%r15), %rax
    movsd %xmm1, (%rax,%r14,8)
    inc %r14
    jmp .Lhll_mix_loop

.Lhll_fl:
    xor %r14, %r14
.Lhll_fl_loop:
    cmp $5, %r14
    jge .Lriemann_done
    lea O_FL(%r15), %rax
    movsd (%rax,%r14,8), %xmm0
    lea O_F5(%r15), %rax
    movsd %xmm0, (%rax,%r14,8)
    inc %r14
    jmp .Lhll_fl_loop

.Lhll_fr:
    xor %r14, %r14
.Lhll_fr_loop:
    cmp $5, %r14
    jge .Lriemann_done
    lea O_FR(%r15), %rax
    movsd (%rax,%r14,8), %xmm0
    lea O_F5(%r15), %rax
    movsd %xmm0, (%rax,%r14,8)
    inc %r14
    jmp .Lhll_fr_loop

.Lnot_hll:
    movsd O_SL(%r15), %xmm0
    movsd .Lc_0(%rip), %xmm1
    comisd %xmm1, %xmm0
    jb .Lnh_check_sr
    xor %r14, %r14
.Lnh_fl_loop:
    cmp $5, %r14
    jge .Lriemann_done
    lea O_FL(%r15), %rax
    movsd (%rax,%r14,8), %xmm0
    lea O_F5(%r15), %rax
    movsd %xmm0, (%rax,%r14,8)
    inc %r14
    jmp .Lnh_fl_loop

.Lnh_check_sr:
    movsd O_SR(%r15), %xmm0
    comisd %xmm1, %xmm0
    jae .Lnh_star
    xor %r14, %r14
.Lnh_fr_loop:
    cmp $5, %r14
    jge .Lriemann_done
    lea O_FR(%r15), %rax
    movsd (%rax,%r14,8), %xmm0
    lea O_F5(%r15), %rax
    movsd %xmm0, (%rax,%r14,8)
    inc %r14
    jmp .Lnh_fr_loop

.Lnh_star:
    movq O_L(%r15), %rsi
    movq O_R(%r15), %rdi

    /* lm = L.DENS*(sl - L.VELX) ; rm = R.DENS*(sr - R.VELX) */
    movsd O_SL(%r15), %xmm0
    subsd 8(%rsi), %xmm0
    mulsd (%rsi), %xmm0
    movsd %xmm0, O_T0(%r15)      /* lm */

    movsd O_SR(%r15), %xmm0
    subsd 8(%rdi), %xmm0
    mulsd (%rdi), %xmm0
    movsd %xmm0, O_T1(%r15)      /* rm */

    /* contact = (rm*R.VELX - lm*L.VELX + L.PRES - R.PRES) / (rm - lm) */
    movsd O_T1(%r15), %xmm0
    mulsd 8(%rdi), %xmm0
    movsd O_T0(%r15), %xmm1
    mulsd 8(%rsi), %xmm1
    subsd %xmm1, %xmm0
    addsd 32(%rsi), %xmm0
    subsd 32(%rdi), %xmm0
    movsd O_T1(%r15), %xmm1
    subsd O_T0(%r15), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, O_T2(%r15)      /* contact */

    /* pstar = lm*(contact - L.VELX) + L.PRES */
    movsd O_T2(%r15), %xmm0
    subsd 8(%rsi), %xmm0
    mulsd O_T0(%r15), %xmm0
    addsd 32(%rsi), %xmm0
    movsd %xmm0, O_T3(%r15)      /* pstar */

    movsd O_T2(%r15), %xmm0
    movsd .Lc_0(%rip), %xmm1
    comisd %xmm1, %xmm0
    jb .Lnh_rstar

    /* star(L, UL, sl, contact, pstar, US) ; numer = sl - L.VELX ; denom = sl - contact */
    movsd O_SL(%r15), %xmm0
    subsd 8(%rsi), %xmm0
    movsd %xmm0, 816+8(%r15)   /* temp numer stash (reuse scratch area beyond O_T3, safe) */
    movsd O_SL(%r15), %xmm1
    subsd O_T2(%r15), %xmm1
    movsd %xmm1, 816+16(%r15)  /* temp denom stash */

    lea O_US(%r15), %rax
    lea O_UL(%r15), %rbx
    movsd (%rsi), %xmm0
    mulsd 816+8(%r15), %xmm0
    divsd 816+16(%r15), %xmm0
    movsd %xmm0, (%rax)           /* us[0] */
    movsd 16(%rbx), %xmm1
    mulsd 816+8(%r15), %xmm1
    divsd 816+16(%r15), %xmm1
    movsd %xmm1, 16(%rax)         /* us[2] */
    movsd 24(%rbx), %xmm2
    mulsd 816+8(%r15), %xmm2
    divsd 816+16(%r15), %xmm2
    movsd %xmm2, 24(%rax)         /* us[3] */
    movsd %xmm0, %xmm3
    mulsd O_T2(%r15), %xmm3
    movsd %xmm3, 8(%rax)          /* us[1] = us0*contact */
    movsd 32(%rbx), %xmm4         /* u[4] */
    mulsd 816+8(%r15), %xmm4      /* u[4]*numer */
    movsd O_T3(%r15), %xmm5       /* pstar */
    mulsd O_T2(%r15), %xmm5       /* pstar*contact */
    addsd %xmm5, %xmm4
    movsd 32(%rsi), %xmm5         /* L.PRES */
    mulsd 8(%rsi), %xmm5          /* L.PRES*L.VELX */
    subsd %xmm5, %xmm4
    divsd 816+16(%r15), %xmm4
    movsd %xmm4, 32(%rax)         /* us[4] */

    xor %r14, %r14
.Lnh_lstar_loop:
    cmp $5, %r14
    jge .Lriemann_done
    lea O_US(%r15), %rax
    movsd (%rax,%r14,8), %xmm0
    lea O_UL(%r15), %rax
    movsd (%rax,%r14,8), %xmm1
    subsd %xmm1, %xmm0
    mulsd O_SL(%r15), %xmm0
    lea O_FL(%r15), %rax
    movsd (%rax,%r14,8), %xmm1
    addsd %xmm1, %xmm0
    lea O_F5(%r15), %rax
    movsd %xmm0, (%rax,%r14,8)
    inc %r14
    jmp .Lnh_lstar_loop

.Lnh_rstar:
    movq O_L(%r15), %rsi
    movq O_R(%r15), %rdi

    movsd O_SR(%r15), %xmm0
    subsd 8(%rdi), %xmm0
    movsd %xmm0, 816+8(%r15)
    movsd O_SR(%r15), %xmm1
    subsd O_T2(%r15), %xmm1
    movsd %xmm1, 816+16(%r15)

    lea O_US(%r15), %rax
    lea O_UR(%r15), %rbx
    movsd (%rdi), %xmm0
    mulsd 816+8(%r15), %xmm0
    divsd 816+16(%r15), %xmm0
    movsd %xmm0, (%rax)
    movsd 16(%rbx), %xmm1
    mulsd 816+8(%r15), %xmm1
    divsd 816+16(%r15), %xmm1
    movsd %xmm1, 16(%rax)
    movsd 24(%rbx), %xmm2
    mulsd 816+8(%r15), %xmm2
    divsd 816+16(%r15), %xmm2
    movsd %xmm2, 24(%rax)
    movsd %xmm0, %xmm3
    mulsd O_T2(%r15), %xmm3
    movsd %xmm3, 8(%rax)
    movsd 32(%rbx), %xmm4
    mulsd 816+8(%r15), %xmm4
    movsd O_T3(%r15), %xmm5
    mulsd O_T2(%r15), %xmm5
    addsd %xmm5, %xmm4
    movsd 32(%rdi), %xmm5
    mulsd 8(%rdi), %xmm5
    subsd %xmm5, %xmm4
    divsd 816+16(%r15), %xmm4
    movsd %xmm4, 32(%rax)

    xor %r14, %r14
.Lnh_rstar_loop:
    cmp $5, %r14
    jge .Lriemann_done
    lea O_US(%r15), %rax
    movsd (%rax,%r14,8), %xmm0
    lea O_UR(%r15), %rax
    movsd (%rax,%r14,8), %xmm1
    subsd %xmm1, %xmm0
    mulsd O_SR(%r15), %xmm0
    lea O_FR(%r15), %rax
    movsd (%rax,%r14,8), %xmm1
    addsd %xmm1, %xmm0
    lea O_F5(%r15), %rax
    movsd %xmm0, (%rax,%r14,8)
    inc %r14
    jmp .Lnh_rstar_loop

.Lriemann_done:
    movq O_FLUX(%r15), %rax
    mov %r12, %rcx
    imul $5, %rcx, %rcx
    lea (%rax,%rcx,8), %rax
    xor %r14, %r14
.Lwrite_flux_loop:
    cmp $5, %r14
    jge .Lwrite_flux_done
    lea O_F5(%r15), %rbx
    movsd (%rbx,%r14,8), %xmm0
    movsd %xmm0, (%rax,%r14,8)
    inc %r14
    jmp .Lwrite_flux_loop
.Lwrite_flux_done:

    movsd O_CVISC(%r15), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .Lskip_visc

    /* a = &Q(c-1,0) = q + 56*(c-1+3) = q + 56*(c+2) ; b = &Q(c,0) = q + 56*(c+3) */
    lea 2(%r12), %rbx
    imul $56, %rbx, %rbx
    lea (%r13,%rbx,1), %r9
    lea 3(%r12), %rbx
    imul $56, %rbx, %rbx
    lea (%r13,%rbx,1), %r10

    movsd 8(%r9), %xmm0
    movsd 8(%r10), %xmm1
    subsd %xmm1, %xmm0
    movsd .Lc_0(%rip), %xmm1
    comisd %xmm1, %xmm0
    ja .Lvisc_dpos
    movsd .Lc_0(%rip), %xmm0
.Lvisc_dpos:
    mulsd O_CVISC(%r15), %xmm0
    movsd %xmm0, O_T0(%r15)

    lea O_UA(%r15), %rax
    movsd (%r9), %xmm0
    movsd %xmm0, (%rax)
    movsd 8(%r9), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, 8(%rax)
    movsd 16(%r9), %xmm3
    movsd %xmm0, %xmm4
    mulsd %xmm3, %xmm4
    movsd %xmm4, 16(%rax)
    movsd 24(%r9), %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, 24(%rax)
    movsd 8(%r9), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r9), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r9), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd .Lc_half(%rip), %xmm1
    addsd 48(%r9), %xmm1
    movsd %xmm1, 32(%rax)

    lea O_UB(%r15), %rax
    movsd (%r10), %xmm0
    movsd %xmm0, (%rax)
    movsd 8(%r10), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, 8(%rax)
    movsd 16(%r10), %xmm3
    movsd %xmm0, %xmm4
    mulsd %xmm3, %xmm4
    movsd %xmm4, 16(%rax)
    movsd 24(%r10), %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, 24(%rax)
    movsd 8(%r10), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd .Lc_half(%rip), %xmm1
    addsd 48(%r10), %xmm1
    movsd %xmm1, 32(%rax)

    movq O_FLUX(%r15), %rax
    mov %r12, %rcx
    imul $5, %rcx, %rcx
    lea (%rax,%rcx,8), %rax
    xor %r14, %r14
.Lvisc_loop:
    cmp $5, %r14
    jge .Lskip_visc
    lea O_UA(%r15), %rbx
    movsd (%rbx,%r14,8), %xmm0
    lea O_UB(%r15), %rbx
    movsd (%rbx,%r14,8), %xmm1
    subsd %xmm1, %xmm0
    mulsd O_T0(%r15), %xmm0
    movsd (%rax,%r14,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rax,%r14,8)
    inc %r14
    jmp .Lvisc_loop

.Lskip_visc:
.Lskip_face:

    xor %r14, %r14
.Lcopy_prevp_loop:
    cmp $7, %r14
    jge .Lcopy_prevp_done
    lea O_QP(%r15), %rax
    movsd (%rax,%r14,8), %xmm0
    lea O_PREVP(%r15), %rax
    movsd %xmm0, (%rax,%r14,8)
    inc %r14
    jmp .Lcopy_prevp_loop
.Lcopy_prevp_done:

    movq O_C(%r15), %rax
    inc %rax
    movq %rax, O_C(%r15)
    jmp .Louter_loop

.Louter_done:
    add $(FRAME_SIZE + 32), %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size ni_faceflux, . - ni_faceflux
