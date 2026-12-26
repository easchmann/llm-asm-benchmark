    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

    .equ P_TINY,       0
    .equ P_SMALLDENS,  8
    .equ P_SMALLPRES, 16
    .equ P_CVISC,     24
    .equ P_HYBRID,    32
    .equ P_F,         40
    .equ P_HLL,       48

    .equ PREVP,       56
    .equ QM,         112
    .equ QP,         168
    .equ UL,         224
    .equ UR,         264
    .equ FL,         304
    .equ FR,         344
    .equ US,         384

    .equ CL,         424
    .equ CR,         432
    .equ SL,         440
    .equ SR,         448
    .equ QS,         456
    .equ NL,         464
    .equ NR,         472
    .equ PS,         480
    .equ SS,         488
    .equ AVISC,      496
    .equ EA,         504
    .equ EB,         512
    .equ DL,         520
    .equ DR,         528

spark_faceflux:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $576, %rsp

    movq %rdi, %r15                  /* n */
    movq %rsi, %r12                  /* q */
    movq %rdx, %r13                  /* shock */
    movq %r8,  %r14                  /* flux */
    movq %rcx, P_HYBRID(%rsp)
    movsd %xmm0, P_TINY(%rsp)
    movsd %xmm1, P_SMALLDENS(%rsp)
    movsd %xmm2, P_SMALLPRES(%rsp)
    movsd %xmm3, P_CVISC(%rsp)

    movq $-1, %rbx                   /* c */

.Louter_loop:
    cmpq %r15, %rbx
    jg .Ldone

    /* flattening(q, c), accumulated in xmm15 */
    movsd .LCOne(%rip), %xmm15
    leaq -1(%rbx), %r9
    leaq 2(%rbx), %r11

.Lflatten_loop:
    leaq 4(%r9), %rax
    imulq $56, %rax, %rax
    leaq (%r12,%rax), %rbp           /* Q(ii,0) */

    movsd 88(%rbp), %xmm0
    subsd -24(%rbp), %xmm0           /* dp */
    movsd 144(%rbp), %xmm1
    subsd -80(%rbp), %xmm1           /* dp2 */

    movapd %xmm0, %xmm2
    andpd .LAbsMask(%rip), %xmm2     /* ad */
    movapd %xmm1, %xmm3
    andpd .LAbsMask(%rip), %xmm3     /* ad2 */

    movsd .LC1e99(%rip), %xmm4
    ucomisd %xmm4, %xmm3
    jbe .Lflat_denominator_ready
    movapd %xmm3, %xmm4
.Lflat_denominator_ready:
    movapd %xmm2, %xmm5
    divsd %xmm4, %xmm5               /* beta */

    movsd 40(%rbp), %xmm6
    mulsd 32(%rbp), %xmm6
    movapd %xmm2, %xmm7
    divsd %xmm6, %xmm7               /* z */

    movsd .LC085(%rip), %xmm6
    subsd %xmm5, %xmm6
    movsd .LC085(%rip), %xmm5
    subsd .LC075(%rip), %xmm5
    divsd %xmm5, %xmm6
    movapd %xmm6, %xmm5              /* f */

    /* f = f < 1 ? f : 1 */
    movsd .LCOne(%rip), %xmm8
    ucomisd %xmm8, %xmm5
    jp .Lflat_set_f_one
    jb .Lflat_upper_clamp_done
.Lflat_set_f_one:
    movapd %xmm8, %xmm5
.Lflat_upper_clamp_done:

    /* f = f > 0 ? f : 0 */
    pxor %xmm8, %xmm8
    ucomisd %xmm8, %xmm5
    ja .Lflat_lower_clamp_done
    pxor %xmm5, %xmm5
.Lflat_lower_clamp_done:

    movsd 64(%rbp), %xmm8            /* Q(ii+1,VELX) */
    ucomisd -48(%rbp), %xmm8         /* Q(ii-1,VELX) */
    jp .Lflat_not_compressing
    jae .Lflat_not_compressing

    movsd .LC075(%rip), %xmm8
    subsd %xmm7, %xmm8
    divsd .LCHalf(%rip), %xmm8       /* fz */

    /* fz = fz < 1 ? fz : 1 */
    movsd .LCOne(%rip), %xmm9
    ucomisd %xmm9, %xmm8
    jp .Lflat_set_fz_one
    jb .Lflat_fz_clamp_done
.Lflat_set_fz_one:
    movapd %xmm9, %xmm8
.Lflat_fz_clamp_done:

    /* f = f > fz ? f : fz */
    ucomisd %xmm8, %xmm5
    ja .Lflat_have_f
    movapd %xmm8, %xmm5
    jmp .Lflat_have_f

.Lflat_not_compressing:
    movsd .LCOne(%rip), %xmm5

.Lflat_have_f:
    /* m = m < f ? m : f */
    ucomisd %xmm5, %xmm15
    jp .Lflat_take_f
    jb .Lflat_keep_m
.Lflat_take_f:
    movapd %xmm5, %xmm15
.Lflat_keep_m:
    incq %r9
    cmpq %r11, %r9
    jl .Lflatten_loop

    movsd %xmm15, P_F(%rsp)

    /* reconstruct(q,c,f,...); rbp points at Q(c-2,0) */
    leaq 2(%rbx), %rax
    imulq $56, %rax, %rax
    leaq (%r12,%rax), %rbp
    xorl %r10d, %r10d                /* v */

.Lreconstruct_loop:
    movsd 0(%rbp,%r10,8), %xmm0      /* s0 */
    movsd 56(%rbp,%r10,8), %xmm1     /* s1 */
    movsd 112(%rbp,%r10,8), %xmm2    /* s2 */
    movsd 168(%rbp,%r10,8), %xmm3    /* s3 */
    movsd 224(%rbp,%r10,8), %xmm4    /* s4 */

    /* b1 */
    movapd %xmm0, %xmm5
    movapd %xmm1, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5               /* t */

    movapd %xmm0, %xmm6
    movapd %xmm1, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm6
    movapd %xmm2, %xmm7
    mulsd .LCThree(%rip), %xmm7
    addsd %xmm7, %xmm6               /* u */

    movapd %xmm5, %xmm8
    mulsd %xmm5, %xmm8
    mulsd .LC13_12(%rip), %xmm8
    movapd %xmm6, %xmm9
    mulsd %xmm6, %xmm9
    mulsd .LCQuarter(%rip), %xmm9
    addsd %xmm9, %xmm8               /* b1 */

    /* b2 */
    movapd %xmm1, %xmm5
    movapd %xmm2, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5               /* t */
    movapd %xmm1, %xmm6
    subsd %xmm3, %xmm6               /* u */

    movapd %xmm5, %xmm9
    mulsd %xmm5, %xmm9
    mulsd .LC13_12(%rip), %xmm9
    movapd %xmm6, %xmm7
    mulsd %xmm6, %xmm7
    mulsd .LCQuarter(%rip), %xmm7
    addsd %xmm7, %xmm9               /* b2 */

    /* b3 */
    movapd %xmm2, %xmm5
    movapd %xmm3, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5               /* t */

    movapd %xmm2, %xmm6
    mulsd .LCThree(%rip), %xmm6
    movapd %xmm3, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6               /* u */

    movapd %xmm5, %xmm10
    mulsd %xmm5, %xmm10
    mulsd .LC13_12(%rip), %xmm10
    movapd %xmm6, %xmm11
    mulsd %xmm6, %xmm11
    mulsd .LCQuarter(%rip), %xmm11
    addsd %xmm11, %xmm10             /* b3 */

    movapd %xmm8, %xmm11
    subsd %xmm10, %xmm11
    andpd .LAbsMask(%rip), %xmm11    /* tau */

    movapd %xmm11, %xmm5
    movapd %xmm8, %xmm6
    addsd .LC1e36(%rip), %xmm6
    divsd %xmm6, %xmm5
    addsd .LCOne(%rip), %xmm5
    movapd %xmm5, %xmm8

    movapd %xmm11, %xmm5
    movapd %xmm9, %xmm6
    addsd .LC1e36(%rip), %xmm6
    divsd %xmm6, %xmm5
    addsd .LCOne(%rip), %xmm5
    movapd %xmm5, %xmm9

    movapd %xmm11, %xmm5
    movapd %xmm10, %xmm6
    addsd .LC1e36(%rip), %xmm6
    divsd %xmm6, %xmm5
    addsd .LCOne(%rip), %xmm5
    movapd %xmm5, %xmm10

    /* Weights for up: 0.1, 0.6, 0.3 */
    movapd %xmm8, %xmm12
    mulsd .LC01(%rip), %xmm12
    movapd %xmm9, %xmm13
    mulsd .LC06(%rip), %xmm13
    movapd %xmm10, %xmm14
    mulsd .LC03(%rip), %xmm14

    movapd %xmm12, %xmm15
    addsd %xmm13, %xmm15
    addsd %xmm14, %xmm15
    movsd .LCOne(%rip), %xmm5
    divsd %xmm15, %xmm5
    movapd %xmm5, %xmm15             /* inv */
    mulsd %xmm15, %xmm12
    mulsd %xmm15, %xmm13
    mulsd %xmm15, %xmm14

    movapd %xmm0, %xmm5
    mulsd .LC2_6(%rip), %xmm5
    movapd %xmm1, %xmm6
    mulsd .LCM7_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd .LC11_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm12, %xmm5

    movapd %xmm1, %xmm6
    mulsd .LCM1_6(%rip), %xmm6
    movapd %xmm2, %xmm7
    mulsd .LC5_6(%rip), %xmm7
    addsd %xmm7, %xmm6
    movapd %xmm3, %xmm7
    mulsd .LC2_6(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm13, %xmm6
    addsd %xmm6, %xmm5

    movapd %xmm2, %xmm6
    mulsd .LC2_6(%rip), %xmm6
    movapd %xmm3, %xmm7
    mulsd .LC5_6(%rip), %xmm7
    addsd %xmm7, %xmm6
    movapd %xmm4, %xmm7
    mulsd .LCM1_6(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm14, %xmm6
    addsd %xmm6, %xmm5

    movapd %xmm5, %xmm6
    mulsd P_F(%rsp), %xmm6
    movsd .LCOne(%rip), %xmm7
    subsd P_F(%rsp), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movapd %xmm6, %xmm5              /* up */

    /* Weights for um: 0.3, 0.6, 0.1 */
    movapd %xmm8, %xmm12
    mulsd .LC03(%rip), %xmm12
    movapd %xmm9, %xmm13
    mulsd .LC06(%rip), %xmm13
    movapd %xmm10, %xmm14
    mulsd .LC01(%rip), %xmm14

    movapd %xmm12, %xmm15
    addsd %xmm13, %xmm15
    addsd %xmm14, %xmm15
    movsd .LCOne(%rip), %xmm6
    divsd %xmm15, %xmm6
    movapd %xmm6, %xmm15
    mulsd %xmm15, %xmm12
    mulsd %xmm15, %xmm13
    mulsd %xmm15, %xmm14

    movapd %xmm0, %xmm6
    mulsd .LCM1_6(%rip), %xmm6
    movapd %xmm1, %xmm7
    mulsd .LC5_6(%rip), %xmm7
    addsd %xmm7, %xmm6
    movapd %xmm2, %xmm7
    mulsd .LC2_6(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm12, %xmm6

    movapd %xmm1, %xmm7
    mulsd .LC2_6(%rip), %xmm7
    movapd %xmm2, %xmm15
    mulsd .LC5_6(%rip), %xmm15
    addsd %xmm15, %xmm7
    movapd %xmm3, %xmm15
    mulsd .LCM1_6(%rip), %xmm15
    addsd %xmm15, %xmm7
    mulsd %xmm13, %xmm7
    addsd %xmm7, %xmm6

    movapd %xmm2, %xmm7
    mulsd .LC11_6(%rip), %xmm7
    movapd %xmm3, %xmm15
    mulsd .LCM7_6(%rip), %xmm15
    addsd %xmm15, %xmm7
    movapd %xmm4, %xmm15
    mulsd .LC2_6(%rip), %xmm15
    addsd %xmm15, %xmm7
    mulsd %xmm14, %xmm7
    addsd %xmm7, %xmm6

    movapd %xmm6, %xmm7
    mulsd P_F(%rsp), %xmm7
    movsd .LCOne(%rip), %xmm15
    subsd P_F(%rsp), %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm7
    movapd %xmm7, %xmm6              /* um */

    /* Monotonicity test */
    movapd %xmm5, %xmm7
    subsd %xmm2, %xmm7
    movapd %xmm2, %xmm15
    subsd %xmm6, %xmm15
    mulsd %xmm15, %xmm7
    pxor %xmm15, %xmm15
    ucomisd %xmm15, %xmm7
    jp .Lrec_pair_ready
    ja .Lrec_pair_ready
    movapd %xmm2, %xmm5
    movapd %xmm2, %xmm6

.Lrec_pair_ready:
    movsd %xmm5, QP(%rsp,%r10,8)
    movsd %xmm6, QM(%rsp,%r10,8)
    incq %r10
    cmpq $7, %r10
    jl .Lreconstruct_loop

    /* Density and pressure floors */
    movsd QP(%rsp), %xmm0
    movsd P_SMALLDENS(%rsp), %xmm1
    ucomisd %xmm1, %xmm0
    jp .Lfloor1_done
    jae .Lfloor1_done
    movsd %xmm1, QP(%rsp)
.Lfloor1_done:

    movsd QP+32(%rsp), %xmm0
    movsd P_SMALLPRES(%rsp), %xmm1
    ucomisd %xmm1, %xmm0
    jp .Lfloor2_done
    jae .Lfloor2_done
    movsd %xmm1, QP+32(%rsp)
.Lfloor2_done:

    movsd QM(%rsp), %xmm0
    movsd P_SMALLDENS(%rsp), %xmm1
    ucomisd %xmm1, %xmm0
    jp .Lfloor3_done
    jae .Lfloor3_done
    movsd %xmm1, QM(%rsp)
.Lfloor3_done:

    movsd QM+32(%rsp), %xmm0
    movsd P_SMALLPRES(%rsp), %xmm1
    ucomisd %xmm1, %xmm0
    jp .Lfloor4_done
    jae .Lfloor4_done
    movsd %xmm1, QM+32(%rsp)
.Lfloor4_done:

    testq %rbx, %rbx
    js .Lcopy_prevp

    /* F = flux + 5*c */
    movq %rbx, %rax
    imulq $40, %rax, %rax
    leaq (%r14,%rax), %rbp

    /* Low-density/low-pressure test from riemann() */
    movsd PREVP(%rsp), %xmm0
    pxor %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .Ltiny_check_rR
    movsd P_TINY(%rsp), %xmm1
    ucomisd %xmm1, %xmm0
    jb .Lriemann_zero
.Ltiny_check_rR:
    movsd QM(%rsp), %xmm0
    pxor %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .Ltiny_check_pL
    movsd P_TINY(%rsp), %xmm1
    ucomisd %xmm1, %xmm0
    jb .Lriemann_zero
.Ltiny_check_pL:
    movsd PREVP+32(%rsp), %xmm0
    pxor %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .Ltiny_check_pR
    movsd P_TINY(%rsp), %xmm1
    ucomisd %xmm1, %xmm0
    jb .Lriemann_zero
.Ltiny_check_pR:
    movsd QM+32(%rsp), %xmm0
    pxor %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .Ltiny_checks_done
    movsd P_TINY(%rsp), %xmm1
    ucomisd %xmm1, %xmm0
    jb .Lriemann_zero
.Ltiny_checks_done:

    movsd PREVP+40(%rsp), %xmm0
    mulsd PREVP+32(%rsp), %xmm0
    divsd PREVP(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, CL(%rsp)

    movsd QM+40(%rsp), %xmm0
    mulsd QM+32(%rsp), %xmm0
    divsd QM(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, CR(%rsp)

    /* SL = min(uL-cL,uR-cR) */
    movsd PREVP+8(%rsp), %xmm0
    subsd CL(%rsp), %xmm0
    movsd QM+8(%rsp), %xmm1
    subsd CR(%rsp), %xmm1
    movapd %xmm1, %xmm2
    ucomisd %xmm1, %xmm0
    jp .Lsl_store
    jae .Lsl_store
    movapd %xmm0, %xmm2
.Lsl_store:
    movsd %xmm2, SL(%rsp)

    /* SR = max(uL+cL,uR+cR) */
    movsd PREVP+8(%rsp), %xmm0
    addsd CL(%rsp), %xmm0
    movsd QM+8(%rsp), %xmm1
    addsd CR(%rsp), %xmm1
    movapd %xmm1, %xmm2
    ucomisd %xmm1, %xmm0
    jbe .Lsr_store
    movapd %xmm0, %xmm2
.Lsr_store:
    movsd %xmm2, SR(%rsp)

    /* UL */
    movsd PREVP(%rsp), %xmm0
    movsd %xmm0, UL(%rsp)
    movsd PREVP+8(%rsp), %xmm1
    movapd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, UL+8(%rsp)
    movapd %xmm0, %xmm2
    mulsd PREVP+16(%rsp), %xmm2
    movsd %xmm2, UL+16(%rsp)
    movapd %xmm0, %xmm2
    mulsd PREVP+24(%rsp), %xmm2
    movsd %xmm2, UL+24(%rsp)

    movsd PREVP+8(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    movsd PREVP+16(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd PREVP+24(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd .LCHalf(%rip), %xmm2
    mulsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    addsd PREVP+48(%rsp), %xmm2
    movsd %xmm2, UL+32(%rsp)

    /* UR */
    movsd QM(%rsp), %xmm0
    movsd %xmm0, UR(%rsp)
    movsd QM+8(%rsp), %xmm1
    movapd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, UR+8(%rsp)
    movapd %xmm0, %xmm2
    mulsd QM+16(%rsp), %xmm2
    movsd %xmm2, UR+16(%rsp)
    movapd %xmm0, %xmm2
    mulsd QM+24(%rsp), %xmm2
    movsd %xmm2, UR+24(%rsp)

    movsd QM+8(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    movsd QM+16(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd QM+24(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd .LCHalf(%rip), %xmm2
    mulsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    addsd QM+48(%rsp), %xmm2
    movsd %xmm2, UR+32(%rsp)

    /* FL */
    movsd PREVP(%rsp), %xmm0
    mulsd PREVP+8(%rsp), %xmm0
    movsd %xmm0, FL(%rsp)
    movapd %xmm0, %xmm1
    mulsd PREVP+8(%rsp), %xmm1
    addsd PREVP+32(%rsp), %xmm1
    movsd %xmm1, FL+8(%rsp)
    movapd %xmm0, %xmm1
    mulsd PREVP+16(%rsp), %xmm1
    movsd %xmm1, FL+16(%rsp)
    movapd %xmm0, %xmm1
    mulsd PREVP+24(%rsp), %xmm1
    movsd %xmm1, FL+24(%rsp)
    movsd UL+32(%rsp), %xmm1
    addsd PREVP+32(%rsp), %xmm1
    mulsd PREVP+8(%rsp), %xmm1
    movsd %xmm1, FL+32(%rsp)

    /* FR */
    movsd QM(%rsp), %xmm0
    mulsd QM+8(%rsp), %xmm0
    movsd %xmm0, FR(%rsp)
    movapd %xmm0, %xmm1
    mulsd QM+8(%rsp), %xmm1
    addsd QM+32(%rsp), %xmm1
    movsd %xmm1, FR+8(%rsp)
    movapd %xmm0, %xmm1
    mulsd QM+16(%rsp), %xmm1
    movsd %xmm1, FR+16(%rsp)
    movapd %xmm0, %xmm1
    mulsd QM+24(%rsp), %xmm1
    movsd %xmm1, FR+24(%rsp)
    movsd UR+32(%rsp), %xmm1
    addsd QM+32(%rsp), %xmm1
    mulsd QM+8(%rsp), %xmm1
    movsd %xmm1, FR+32(%rsp)

    /* hll = hybrid && (shock[c] || shock[c+1]) */
    movq $0, P_HLL(%rsp)
    cmpq $0, P_HYBRID(%rsp)
    je .Lhll_flag_done
    movq 0(%r13,%rbx,8), %rax
    orq 8(%r13,%rbx,8), %rax
    je .Lhll_flag_done
    movq $1, P_HLL(%rsp)
.Lhll_flag_done:

    cmpq $0, P_HLL(%rsp)
    je .Lriemann_hllc

    pxor %xmm0, %xmm0
    movsd SL(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    ja .Lcopy_fl

    movsd SR(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    jp .Lhll_formula
    jb .Lcopy_fr

.Lhll_formula:
    xorl %eax, %eax
.Lhll_loop:
    movsd SR(%rsp), %xmm0
    mulsd FL(%rsp,%rax), %xmm0
    movsd SL(%rsp), %xmm1
    mulsd FR(%rsp,%rax), %xmm1
    subsd %xmm1, %xmm0

    movsd SR(%rsp), %xmm2
    mulsd SL(%rsp), %xmm2
    movsd UR(%rsp,%rax), %xmm3
    subsd UL(%rsp,%rax), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0

    movsd SR(%rsp), %xmm1
    subsd SL(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 0(%rbp,%rax)

    addq $8, %rax
    cmpq $40, %rax
    jne .Lhll_loop
    jmp .Lafter_riemann

.Lriemann_hllc:
    pxor %xmm0, %xmm0
    movsd SL(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    jae .Lcopy_fl

    /* qs numerator */
    movsd SR(%rsp), %xmm0
    subsd QM+8(%rsp), %xmm0
    movsd QM(%rsp), %xmm1
    mulsd QM+8(%rsp), %xmm1
    mulsd %xmm0, %xmm1

    movsd SL(%rsp), %xmm0
    subsd PREVP+8(%rsp), %xmm0
    movsd PREVP(%rsp), %xmm2
    mulsd PREVP+8(%rsp), %xmm2
    mulsd %xmm0, %xmm2

    subsd %xmm2, %xmm1
    addsd PREVP+32(%rsp), %xmm1
    subsd QM+32(%rsp), %xmm1

    /* qs denominator */
    movsd SR(%rsp), %xmm0
    subsd QM+8(%rsp), %xmm0
    movsd QM(%rsp), %xmm2
    mulsd %xmm0, %xmm2

    movsd SL(%rsp), %xmm0
    subsd PREVP+8(%rsp), %xmm0
    movsd PREVP(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm2

    divsd %xmm2, %xmm1
    movsd %xmm1, QS(%rsp)

    movsd SL(%rsp), %xmm0
    subsd PREVP+8(%rsp), %xmm0
    movsd %xmm0, NL(%rsp)
    movsd SR(%rsp), %xmm0
    subsd QM+8(%rsp), %xmm0
    movsd %xmm0, NR(%rsp)

    movsd NL(%rsp), %xmm0
    mulsd PREVP(%rsp), %xmm0
    movsd QS(%rsp), %xmm1
    subsd PREVP+8(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd PREVP+32(%rsp), %xmm0
    movsd %xmm0, PS(%rsp)

    pxor %xmm0, %xmm0
    movsd QS(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    jae .Lstar_left

    movsd SR(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    jae .Lstar_right
    jmp .Lcopy_fr

.Lstar_left:
    movsd SL(%rsp), %xmm0
    movsd %xmm0, SS(%rsp)
    subsd QS(%rsp), %xmm0
    movsd %xmm0, DL(%rsp)
    leaq UL(%rsp), %r10
    leaq FL(%rsp), %r11

    movsd UL(%rsp), %xmm0
    mulsd NL(%rsp), %xmm0
    divsd DL(%rsp), %xmm0
    movsd %xmm0, US(%rsp)
    mulsd QS(%rsp), %xmm0
    movsd %xmm0, US+8(%rsp)

    movsd UL+16(%rsp), %xmm0
    mulsd NL(%rsp), %xmm0
    divsd DL(%rsp), %xmm0
    movsd %xmm0, US+16(%rsp)

    movsd UL+24(%rsp), %xmm0
    mulsd NL(%rsp), %xmm0
    divsd DL(%rsp), %xmm0
    movsd %xmm0, US+24(%rsp)

    movsd UL+32(%rsp), %xmm0
    mulsd NL(%rsp), %xmm0
    divsd DL(%rsp), %xmm0
    movsd PS(%rsp), %xmm1
    mulsd QS(%rsp), %xmm1
    movsd PREVP+32(%rsp), %xmm2
    mulsd PREVP+8(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd DL(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, US+32(%rsp)
    jmp .Lstar_finish

.Lstar_right:
    movsd SR(%rsp), %xmm0
    movsd %xmm0, SS(%rsp)
    subsd QS(%rsp), %xmm0
    movsd %xmm0, DR(%rsp)
    leaq UR(%rsp), %r10
    leaq FR(%rsp), %r11

    movsd UR(%rsp), %xmm0
    mulsd NR(%rsp), %xmm0
    divsd DR(%rsp), %xmm0
    movsd %xmm0, US(%rsp)
    mulsd QS(%rsp), %xmm0
    movsd %xmm0, US+8(%rsp)

    movsd UR+16(%rsp), %xmm0
    mulsd NR(%rsp), %xmm0
    divsd DR(%rsp), %xmm0
    movsd %xmm0, US+16(%rsp)

    movsd UR+24(%rsp), %xmm0
    mulsd NR(%rsp), %xmm0
    divsd DR(%rsp), %xmm0
    movsd %xmm0, US+24(%rsp)

    movsd UR+32(%rsp), %xmm0
    mulsd NR(%rsp), %xmm0
    divsd DR(%rsp), %xmm0
    movsd PS(%rsp), %xmm1
    mulsd QS(%rsp), %xmm1
    movsd QM+32(%rsp), %xmm2
    mulsd QM+8(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd DR(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, US+32(%rsp)

.Lstar_finish:
    xorl %eax, %eax
.Lstar_flux_loop:
    movsd (%r11,%rax), %xmm0
    movsd SS(%rsp), %xmm1
    movsd US(%rsp,%rax), %xmm2
    subsd (%r10,%rax), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%rbp,%rax)
    addq $8, %rax
    cmpq $40, %rax
    jne .Lstar_flux_loop
    jmp .Lafter_riemann

.Lriemann_zero:
    pxor %xmm0, %xmm0
    movsd %xmm0, 0(%rbp)
    movsd %xmm0, 8(%rbp)
    movsd %xmm0, 16(%rbp)
    movsd %xmm0, 24(%rbp)
    movsd %xmm0, 32(%rbp)
    jmp .Lafter_riemann

.Lcopy_fl:
    leaq FL(%rsp), %r10
    jmp .Lcopy_riemann_flux

.Lcopy_fr:
    leaq FR(%rsp), %r10

.Lcopy_riemann_flux:
    xorl %eax, %eax
.Lcopy_riemann_loop:
    movsd (%r10,%rax), %xmm0
    movsd %xmm0, 0(%rbp,%rax)
    addq $8, %rax
    cmpq $40, %rax
    jne .Lcopy_riemann_loop

.Lafter_riemann:
    /* r10 = &Q(c-1,0), r11 = &Q(c,0) */
    leaq 3(%rbx), %rax
    imulq $56, %rax, %rax
    leaq (%r12,%rax), %r10
    leaq 4(%rbx), %rax
    imulq $56, %rax, %rax
    leaq (%r12,%rax), %r11

    /* avisc = cvisc * max(a.u-b.u, 0) */
    movsd 8(%r10), %xmm0
    subsd 8(%r11), %xmm0
    pxor %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .Lavisc_positive
    pxor %xmm0, %xmm0
.Lavisc_positive:
    mulsd P_CVISC(%rsp), %xmm0
    movsd %xmm0, AVISC(%rsp)

    /* Total energy of cell a */
    movsd 8(%r10), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 0(%r10), %xmm2
    mulsd .LCHalf(%rip), %xmm2
    mulsd %xmm1, %xmm2
    addsd 48(%r10), %xmm2
    movsd %xmm2, EA(%rsp)

    /* Total energy of cell b */
    movsd 8(%r11), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r11), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r11), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 0(%r11), %xmm2
    mulsd .LCHalf(%rip), %xmm2
    mulsd %xmm1, %xmm2
    addsd 48(%r11), %xmm2
    movsd %xmm2, EB(%rsp)

    /* Mass flux viscosity */
    movsd 0(%r10), %xmm0
    subsd 0(%r11), %xmm0
    mulsd AVISC(%rsp), %xmm0
    addsd 0(%rbp), %xmm0
    movsd %xmm0, 0(%rbp)

    /* X-momentum flux viscosity */
    movsd 0(%r10), %xmm0
    mulsd 8(%r10), %xmm0
    movsd 0(%r11), %xmm1
    mulsd 8(%r11), %xmm1
    subsd %xmm1, %xmm0
    mulsd AVISC(%rsp), %xmm0
    addsd 8(%rbp), %xmm0
    movsd %xmm0, 8(%rbp)

    /* Y-momentum flux viscosity */
    movsd 0(%r10), %xmm0
    mulsd 16(%r10), %xmm0
    movsd 0(%r11), %xmm1
    mulsd 16(%r11), %xmm1
    subsd %xmm1, %xmm0
    mulsd AVISC(%rsp), %xmm0
    addsd 16(%rbp), %xmm0
    movsd %xmm0, 16(%rbp)

    /* Z-momentum flux viscosity */
    movsd 0(%r10), %xmm0
    mulsd 24(%r10), %xmm0
    movsd 0(%r11), %xmm1
    mulsd 24(%r11), %xmm1
    subsd %xmm1, %xmm0
    mulsd AVISC(%rsp), %xmm0
    addsd 24(%rbp), %xmm0
    movsd %xmm0, 24(%rbp)

    /* Energy flux viscosity */
    movsd EA(%rsp), %xmm0
    subsd EB(%rsp), %xmm0
    mulsd AVISC(%rsp), %xmm0
    addsd 32(%rbp), %xmm0
    movsd %xmm0, 32(%rbp)

.Lcopy_prevp:
    xorl %eax, %eax
.Lcopy_prevp_loop:
    movsd QP(%rsp,%rax), %xmm0
    movsd %xmm0, PREVP(%rsp,%rax)
    addq $8, %rax
    cmpq $56, %rax
    jne .Lcopy_prevp_loop

    incq %rbx
    jmp .Louter_loop

.Ldone:
    addq $576, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .p2align 4
.LAbsMask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .p2align 3
.LCOne:
    .double 1.0
.LC1e99:
    .double 1e-99
.LC085:
    .double 0.85
.LC075:
    .double 0.75
.LCHalf:
    .double 0.5
.LCThree:
    .double 3.0
.LC13_12:
    .double 1.0833333333333333333
.LCQuarter:
    .double 0.25
.LC1e36:
    .double 1e-36
.LC01:
    .double 0.1
.LC06:
    .double 0.6
.LC03:
    .double 0.3
.LC2_6:
    .double 0.3333333333333333333
.LCM7_6:
    .double -1.1666666666666666667
.LC11_6:
    .double 1.8333333333333333333
.LCM1_6:
    .double -0.1666666666666666667
.LC5_6:
    .double 0.8333333333333333333

    .section .note.GNU-stack,"",@progbits
