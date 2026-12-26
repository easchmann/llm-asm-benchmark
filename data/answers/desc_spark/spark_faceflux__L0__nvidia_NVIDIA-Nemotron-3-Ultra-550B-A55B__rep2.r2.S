.section .rodata
.align 16
CONST_1_0:        .double 1.0
CONST_0_0:        .double 0.0
CONST_0_85:       .double 0.85
CONST_0_75:       .double 0.75
CONST_0_25:       .double 0.25
CONST_1e_99:      .double 1e-99
CONST_0_1:        .double 0.1
CONST_0_6:        .double 0.6
CONST_0_3:        .double 0.3
CONST_13_12:      .double 13.0/12.0
CONST_0_25_2:     .double 0.25
CONST_1e_36:      .double 1e-36
CONST_2_6:        .double 2.0/6.0
CONST_m7_6:       .double -7.0/6.0
CONST_11_6:       .double 11.0/6.0
CONST_m1_6:       .double -1.0/6.0
CONST_5_6:        .double 5.0/6.0
CONST_0_5:        .double 0.5
CONST_ABS_MASK:   .quad 0x7FFFFFFFFFFFFFFF
CONST_2_0:        .double 2.0
CONST_4_0:        .double 4.0
CONST_3_0:        .double 3.0
CONST_m1_0:       .double -1.0
CONST_0_75_2:     .double 0.75
CONST_0_5_2:      .double 0.5
CONST_0_1_2:      .double 0.1
CONST_0_6_2:      .double 0.6
CONST_0_3_2:      .double 0.3
CONST_10_0:       .double 10.0
CONST_6_0:        .double 6.0
CONST_0_15:       .double 0.15
CONST_0_85_2:     .double 0.85
CONST_0_75_3:     .double 0.75
CONST_0_25_3:     .double 0.25

.section .text
.align 16
.globl spark_faceflux
.type spark_faceflux, @function
spark_faceflux:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    subq    $2048, %rsp

    movq    %rdi, %r12        # n
    movq    %rsi, %r13        # q
    movq    %rdx, %r14        # shock
    movq    %rcx, %rbx        # hybrid
    movq    %r8,  %r15        # flux
    movsd   %xmm0, -200(%rbp) # tiny
    movsd   %xmm1, -208(%rbp) # smalldens
    movsd   %xmm2, -216(%rbp) # smallpres
    movsd   %xmm3, -224(%rbp) # cvisc

    pxor    %xmm0, %xmm0
    movaps  %xmm0, -56(%rbp)
    movaps  %xmm0, -48(%rbp)
    movaps  %xmm0, -40(%rbp)
    movsd   %xmm0, -32(%rbp)

    movq    $-1, %r9

.Lloop_test:
    cmpq    %r12, %r9
    jg      .Lloop_end

    movsd   CONST_1_0(%rip), %xmm4
    movsd   %xmm4, -176(%rbp)

    leaq    -1(%r9), %r10
    movq    $3, %r11

.Lflatten_loop:
    movq    %r10, %rax
    addq    $4, %rax
    imulq   $56, %rax
    addq    %r13, %rax

    movsd   88(%rax), %xmm5
    movsd   -24(%rax), %xmm6
    subsd   %xmm6, %xmm5

    movsd   144(%rax), %xmm7
    movsd   -80(%rax), %xmm8
    subsd   %xmm8, %xmm7

    movapd  %xmm5, %xmm9
    andpd   CONST_ABS_MASK(%rip), %xmm9
    movapd  %xmm7, %xmm10
    andpd   CONST_ABS_MASK(%rip), %xmm10

    movsd   CONST_1e_99(%rip), %xmm11
    maxsd   %xmm11, %xmm10
    divsd   %xmm10, %xmm9

    movsd   40(%rax), %xmm11
    movsd   32(%rax), %xmm12
    mulsd   %xmm12, %xmm11
    movapd  %xmm5, %xmm13
    andpd   CONST_ABS_MASK(%rip), %xmm13
    divsd   %xmm11, %xmm13
    movsd   %xmm13, -184(%rbp)

    movsd   CONST_0_85(%rip), %xmm11
    subsd   %xmm9, %xmm11
    movsd   CONST_0_1(%rip), %xmm12
    divsd   %xmm12, %xmm11

    movsd   CONST_1_0(%rip), %xmm12
    minsd   %xmm12, %xmm11
    movsd   CONST_0_0(%rip), %xmm12
    maxsd   %xmm12, %xmm11

    movsd   64(%rax), %xmm12
    movsd   -48(%rax), %xmm13
    subsd   %xmm13, %xmm12
    movsd   -184(%rbp), %xmm13

    ucomisd %xmm12, CONST_0_0(%rip)
    jae     .Lflatten_no_fz

    movsd   CONST_0_75(%rip), %xmm12
    subsd   %xmm13, %xmm12
    movsd   CONST_0_5(%rip), %xmm14
    divsd   %xmm14, %xmm12
    movsd   CONST_1_0(%rip), %xmm14
    minsd   %xmm14, %xmm12
    movsd   CONST_0_0(%rip), %xmm14
    maxsd   %xmm14, %xmm12
    maxsd   %xmm12, %xmm11

.Lflatten_no_fz:
    movsd   -176(%rbp), %xmm12
    minsd   %xmm11, %xmm12
    movsd   %xmm12, -176(%rbp)

    incq    %r10
    decq    %r11
    jnz     .Lflatten_loop

    movsd   -176(%rbp), %xmm4

    xorl    %eax, %eax
    movl    %eax, -192(%rbp)

.Lrecon_loop_v:
    movl    -192(%rbp), %eax
    cmpl    $7, %eax
    jge     .Lrecon_done_v

    movq    %r9, %rax
    addq    $2, %rax
    imulq   $56, %rax
    addq    %r13, %rax

    movl    %eax, %ecx
    shlq    $3, %rcx

    movq    %rax, %r8
    addq    %rcx, %r8
    movq    %rax, %rcx
    addq    $56, %rcx
    addq    %rcx, %rcx? No, we need separate registers. Let's use stack for bases.
    movq    %rax, -232(%rbp)
    movq    %r9, -240(%rbp)
    movq    %r12, -248(%rbp)

    movq    -232(%rbp), %r8
    addq    %rcx, %r8
    movq    -232(%rbp), %r9
    addq    $56, %r9
    addq    %rcx, %r9
    movq    -232(%rbp), %r10
    addq    $112, %r10
    addq    %rcx, %r10
    movq    -232(%rbp), %r11
    addq    $168, %r11
    addq    %rcx, %r11
    movq    -232(%rbp), %r12
    addq    $224, %r12
    addq    %rcx, %r12

    movsd   (%r8), %xmm5
    movsd   (%r9), %xmm6
    movsd   (%r10), %xmm7
    movsd   (%r11), %xmm8
    movsd   (%r12), %xmm9

    movq    -240(%rbp), %r9
    movq    -248(%rbp), %r12

    movapd  %xmm5, %xmm10
    mulsd   CONST_2_0(%rip), %xmm6
    subsd   %xmm6, %xmm10
    addsd   %xmm7, %xmm10
    movapd  %xmm5, %xmm11
    mulsd   CONST_4_0(%rip), %xmm6
    subsd   %xmm6, %xmm11
    movapd  %xmm7, %xmm12
    mulsd   CONST_3_0(%rip), %xmm12
    addsd   %xmm12, %xmm11
    mulsd   %xmm10, %xmm10
    mulsd   %xmm11, %xmm11
    movapd  %xmm10, %xmm13
    mulsd   CONST_13_12(%rip), %xmm13
    movapd  %xmm11, %xmm14
    mulsd   CONST_0_25(%rip), %xmm14
    addsd   %xmm14, %xmm13

    movapd  %xmm6, %xmm10
    mulsd   CONST_2_0(%rip), %xmm7
    subsd   %xmm7, %xmm10
    addsd   %xmm8, %xmm10
    movapd  %xmm6, %xmm11
    subsd   %xmm8, %xmm11
    mulsd   %xmm10, %xmm10
    mulsd   %xmm11, %xmm11
    movapd  %xmm10, %xmm14
    mulsd   CONST_13_12(%rip), %xmm14
    movapd  %xmm11, %xmm15
    mulsd   CONST_0_25(%rip), %xmm15
    addsd   %xmm15, %xmm14

    movapd  %xmm7, %xmm10
    mulsd   CONST_2_0(%rip), %xmm8
    subsd   %xmm8, %xmm10
    addsd   %xmm9, %xmm10
    movapd  %xmm7, %xmm11
    mulsd   CONST_3_0(%rip), %xmm11
    movapd  %xmm8, %xmm12
    mulsd   CONST_4_0(%rip), %xmm12
    subsd   %xmm12, %xmm11
    addsd   %xmm9, %xmm11
    mulsd   %xmm10, %xmm10
    mulsd   %xmm11, %xmm11
    movapd  %xmm10, %xmm15
    mulsd   CONST_13_12(%rip), %xmm15
    movapd  %xmm11, %xmm0
    mulsd   CONST_0_25(%rip), %xmm0
    addsd   %xmm0, %xmm15

    movapd  %xmm13, %xmm0
    subsd   %xmm15, %xmm0
    andpd   CONST_ABS_MASK(%rip), %xmm0
    movsd   %xmm0, -256(%rbp)

    movsd   -256(%rbp), %xmm0
    movsd   CONST_1e_36(%rip), %xmm1
    addsd   %xmm1, %xmm13
    divsd   %xmm13, %xmm0
    addsd   CONST_1_0(%rip), %xmm0
    movsd   %xmm0, -184(%rbp)

    movsd   -256(%rbp), %xmm0
    movsd   CONST_1e_36(%rip), %xmm1
    addsd   %xmm1, %xmm14
    divsd   %xmm14, %xmm0
    addsd   CONST_1_0(%rip), %xmm0
    movsd   %xmm0, -264(%rbp)

    movsd   -256(%rbp), %xmm0
    movsd   CONST_1e_36(%rip), %xmm1
    addsd   %xmm1, %xmm15
    divsd   %xmm15, %xmm0
    addsd   CONST_1_0(%rip), %xmm0
    movsd   %xmm0, -272(%rbp)

    movsd   -184(%rbp), %xmm0
    mulsd   CONST_0_1(%rip), %xmm0
    movsd   %xmm0, -280(%rbp)
    movsd   -264(%rbp), %xmm0
    mulsd   CONST_0_6(%rip), %xmm0
    movsd   %xmm0, -288(%rbp)
    movsd   -272(%rbp), %xmm0
    mulsd   CONST_0_3(%rip), %xmm0
    movsd   %xmm0, -296(%rbp)

    movsd   -280(%rbp), %xmm0
    addsd   -288(%rbp), %xmm0
    addsd   -296(%rbp), %xmm0
    movsd   CONST_1_0(%rip), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -304(%rbp)

    movsd   -280(%rbp), %xmm0
    movapd  %xmm5, %xmm1
    mulsd   CONST_2_6(%rip), %xmm1
    movapd  %xmm6, %xmm2
    mulsd   CONST_m7_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movapd  %xmm7, %xmm2
    mulsd   CONST_11_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   -288(%rbp), %xmm0
    movapd  %xmm6, %xmm2
    mulsd   CONST_m1_6(%rip), %xmm2
    movapd  %xmm7, %xmm3
    mulsd   CONST_5_6(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movapd  %xmm8, %xmm3
    mulsd   CONST_2_6(%rip), %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2

    movsd   -296(%rbp), %xmm0
    movapd  %xmm7, %xmm3
    mulsd   CONST_2_6(%rip), %xmm3
    movapd  %xmm8, %xmm4
    mulsd   CONST_5_6(%rip), %xmm4
    addsd   %xmm4, %xmm3
    movapd  %xmm9, %xmm4
    mulsd   CONST_m1_6(%rip), %xmm4
    addsd   %xmm4, %xmm3
    mulsd   %xmm0, %xmm3

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   -304(%rbp), %xmm1

    movsd   -176(%rbp), %xmm0
    movapd  %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   CONST_1_0(%rip), %xmm3
    subsd   %xmm0, %xmm3
    mulsd   %xmm7, %xmm3
    addsd   %xmm3, %xmm2

    movsd   -184(%rbp), %xmm0
    mulsd   CONST_0_3(%rip), %xmm0
    movsd   %xmm0, -280(%rbp)
    movsd   -264(%rbp), %xmm0
    mulsd   CONST_0_6(%rip), %xmm0
    movsd   %xmm0, -288(%rbp)
    movsd   -272(%rbp), %xmm0
    mulsd   CONST_0_1(%rip), %xmm0
    movsd   %xmm0, -296(%rbp)

    movsd   -280(%rbp), %xmm0
    addsd   -288(%rbp), %xmm0
    addsd   -296(%rbp), %xmm0
    movsd   CONST_1_0(%rip), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -304(%rbp)

    movsd   -280(%rbp), %xmm0
    movapd  %xmm5, %xmm3
    mulsd   CONST_m1_6(%rip), %xmm3
    movapd  %xmm6, %xmm4
    mulsd   CONST_5_6(%rip), %xmm4
    addsd   %xmm4, %xmm3
    movapd  %xmm7, %xmm4
    mulsd   CONST_2_6(%rip), %xmm4
    addsd   %xmm4, %xmm3
    mulsd   %xmm0, %xmm3

    movsd   -288(%rbp), %xmm0
    movapd  %xmm6, %xmm4
    mulsd   CONST_2_6(%rip), %xmm4
    movapd  %xmm7, %xmm5
    mulsd   CONST_5_6(%rip), %xmm5
    addsd   %xmm5, %xmm4
    movapd  %xmm8, %xmm5
    mulsd   CONST_m1_6(%rip), %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4

    movsd   -296(%rbp), %xmm0
    movapd  %xmm7, %xmm5
    mulsd   CONST_11_6(%rip), %xmm5
    movapd  %xmm8, %xmm6
    mulsd   CONST_m7_6(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm9, %xmm6
    mulsd   CONST_2_6(%rip), %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm0, %xmm5

    addsd   %xmm4, %xmm3
    addsd   %xmm5, %xmm3
    mulsd   -304(%rbp), %xmm3

    movsd   -176(%rbp), %xmm0
    movapd  %xmm3, %xmm4
    mulsd   %xmm0, %xmm4
    movsd   CONST_1_0(%rip), %xmm5
    subsd   %xmm0, %xmm5
    mulsd   %xmm7, %xmm5
    addsd   %xmm5, %xmm4

    movapd  %xmm2, %xmm0
    subsd   %xmm7, %xmm0
    movapd  %xmm7, %xmm1
    subsd   %xmm4, %xmm1
    mulsd   %xmm1, %xmm0
    ucomisd %xmm0, CONST_0_0(%rip)
    jg      .Lrecon_no_clip
    movapd  %xmm7, %xmm2
    movapd  %xmm7, %xmm4

.Lrecon_no_clip:
    movl    -192(%rbp), %eax
    shlq    $3, %rax
    leaq    -168(%rbp,%rax), %r8
    leaq    -112(%rbp,%rax), %r9
    movsd   %xmm2, (%r8)
    movsd   %xmm4, (%r9)

    incl    -192(%rbp)
    jmp     .Lrecon_loop_v

.Lrecon_done_v:
    movsd   -208(%rbp), %xmm0
    movsd   -168(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lqp_dens_ok
    movsd   %xmm0, -168(%rbp)
.Lqp_dens_ok:
    movsd   -216(%rbp), %xmm0
    movsd   -152(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lqp_pres_ok
    movsd   %xmm0, -152(%rbp)
.Lqp_pres_ok:
    movsd   -208(%rbp), %xmm0
    movsd   -112(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lqm_dens_ok
    movsd   %xmm0, -112(%rbp)
.Lqm_dens_ok:
    movsd   -216(%rbp), %xmm0
    movsd   -96(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lqm_pres_ok
    movsd   %xmm0, -96(%rbp)
.Lqm_pres_ok:

    movq    %r9, %rax
    testq   %rax, %rax
    jl      .Lskip_riemann

    movq    %rbx, %rax
    testq   %rax, %rax
    jz      .Lhll_false
    movq    %r14, %rcx
    movq    (%rcx,%rax,8), %rdx
    movq    8(%rcx,%rax,8), %rsi
    orq     %rsi, %rdx
    testq   %rdx, %rdx
    jz      .Lhll_false
    movq    $1, %rax
    jmp     .Lhll_done
.Lhll_false:
    movq    $0, %rax
.Lhll_done:
    movq    %rax, -312(%rbp)

    movsd   -56(%rbp), %xmm5
    movsd   -48(%rbp), %xmm6
    movsd   -40(%rbp), %xmm7
    movsd   -32(%rbp), %xmm8
    movsd   -24(%rbp), %xmm9
    movsd   -16(%rbp), %xmm10
    movsd   -8(%rbp),  %xmm11

    movsd   -112(%rbp), %xmm12
    movsd   -104(%rbp), %xmm13
    movsd   -96(%rbp),  %xmm14
    movsd   -88(%rbp),  %xmm15
    movsd   -80(%rbp),  %xmm0
    movsd   -72(%rbp),  %xmm1
    movsd   -64(%rbp),  %xmm2

    movsd   -200(%rbp), %xmm3
    ucomisd %xmm5, %xmm3
    jbe     .Ltiny_check_rL
    movsd   CONST_0_0(%rip), %xmm3
    ucomisd %xmm5, %xmm3
    ja      .Ltiny_zero
.Ltiny_check_rL:
    ucomisd %xmm12, %xmm3
    jbe     .Ltiny_check_pL
    movsd   CONST_0_0(%rip), %xmm3
    ucomisd %xmm12, %xmm3
    ja      .Ltiny_zero
.Ltiny_check_pL:
    ucomisd %xmm9, %xmm3
    jbe     .Ltiny_check_pR
    movsd   CONST_0_0(%rip), %xmm3
    ucomisd %xmm9, %xmm3
    ja      .Ltiny_zero
.Ltiny_check_pR:
    ucomisd %xmm0, %xmm3
    jbe     .Ltiny_done
    movsd   CONST_0_0(%rip), %xmm3
    ucomisd %xmm0, %xmm3
    ja      .Ltiny_zero
.Ltiny_done:
    jmp     .Lriemann_cont
.Ltiny_zero:
    pxor    %xmm3, %xmm3
    movsd   %xmm3, -488(%rbp)
    movsd   %xmm3, -496(%rbp)
    movsd   %xmm3, -504(%rbp)
    movsd   %xmm3, -512(%rbp)
    movsd   %xmm3, -520(%rbp)
    jmp     .Lriemann_done

.Lriemann_cont:
    mulsd   %xmm9, %xmm10
    divsd   %xmm5, %xmm10
    sqrtsd  %xmm10, %xmm10
    mulsd   %xmm0, %xmm1
    divsd   %xmm12, %xmm1
    sqrtsd  %xmm1, %xmm1

    movapd  %xmm6, %xmm3
    subsd   %xmm10, %xmm3
    movapd  %xmm13, %xmm4
    subsd   %xmm1, %xmm4
    ucomisd %xmm4, %xmm3
    jbe     .Lsl_done
    movapd  %xmm4, %xmm3
.Lsl_done:
    movsd   %xmm3, -320(%rbp)

    movapd  %xmm6, %xmm3
    addsd   %xmm10, %xmm3
    movapd  %xmm13, %xmm4
    addsd   %xmm1, %xmm4
    ucomisd %xmm4, %xmm3
    jae     .Lsr_done
    movapd  %xmm4, %xmm3
.Lsr_done:
    movsd   %xmm3, -328(%rbp)

    movapd  %xmm6, %xmm3
    mulsd   %xmm6, %xmm3
    movapd  %xmm7, %xmm4
    mulsd   %xmm7, %xmm4
    addsd   %xmm4, %xmm3
    movapd  %xmm8, %xmm4
    mulsd   %xmm8, %xmm4
    addsd   %xmm4, %xmm3

    movapd  %xmm5, %xmm4
    mulsd   %xmm6, %xmm4
    movsd   %xmm5, -336(%rbp)
    movsd   %xmm4, -344(%rbp)
    movapd  %xmm5, %xmm4
    mulsd   %xmm7, %xmm4
    movsd   %xmm4, -352(%rbp)
    movapd  %xmm5, %xmm4
    mulsd   %xmm8, %xmm4
    movsd   %xmm4, -360(%rbp)
    movapd  %xmm5, %xmm4
    mulsd   %xmm3, %xmm4
    mulsd   CONST_0_5(%rip), %xmm4
    addsd   %xmm11, %xmm4
    movsd   %xmm4, -368(%rbp)

    movsd   -344(%rbp), %xmm4
    movsd   %xmm4, -376(%rbp)
    movapd  %xmm4, %xmm5
    mulsd   %xmm6, %xmm5
    addsd   %xmm9, %xmm5
    movsd   %xmm5, -384(%rbp)
    movapd  %xmm4, %xmm5
    mulsd   %xmm7, %xmm5
    movsd   %xmm5, -392(%rbp)
    movapd  %xmm4, %xmm5
    mulsd   %xmm8, %xmm5
    movsd   %xmm5, -400(%rbp)
    movsd   -368(%rbp), %xmm5
    addsd   %xmm9, %xmm5
    mulsd   %xmm6, %xmm5
    movsd   %xmm5, -408(%rbp)

    movapd  %xmm13, %xmm3
    mulsd   %xmm13, %xmm3
    movapd  %xmm14, %xmm4
    mulsd   %xmm14, %xmm4
    addsd   %xmm4, %xmm3
    movapd  %xmm15, %xmm4
    mulsd   %xmm15, %xmm4
    addsd   %xmm4, %xmm3

    movapd  %xmm12, %xmm4
    mulsd   %xmm13, %xmm4
    movsd   %xmm12, -416(%rbp)
    movsd   %xmm4, -424(%rbp)
    movapd  %xmm12, %xmm4
    mulsd   %xmm14, %xmm4
    movsd   %xmm4, -432(%rbp)
    movapd  %xmm12, %xmm4
    mulsd   %xmm15, %xmm4
    movsd   %xmm4, -440(%rbp)
    movapd  %xmm12, %xmm4
    mulsd   %xmm3, %xmm4
    mulsd   CONST_0_5(%rip), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, -448(%rbp)

    movsd   -424(%rbp), %xmm4
    movsd   %xmm4, -456(%rbp)
    movapd  %xmm4, %xmm5
    mulsd   %xmm13, %xmm5
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -464(%rbp)
    movapd  %xmm4, %xmm5
    mulsd   %xmm14, %xmm5
    movsd   %xmm5, -472(%rbp)
    movapd  %xmm4, %xmm5
    mulsd   %xmm15, %xmm5
    movsd   %xmm5, -480(%rbp)
    movsd   -448(%rbp), %xmm5
    addsd   %xmm0, %xmm5
    mulsd   %xmm13, %xmm5
    movsd   %xmm5, -488(%rbp)

    movq    -312(%rbp), %rax
    testq   %rax, %rax
    jz      .Lnot_hll

    movsd   -320(%rbp), %xmm3
    ucomisd %xmm3, CONST_0_0(%rip)
    jbe     .Lhll_sl_not_pos
    movsd   -376(%rbp), %xmm3; movsd %xmm3, -488(%rbp)
    movsd   -384(%rbp), %xmm3; movsd %xmm3, -496(%rbp)
    movsd   -392(%rbp), %xmm3; movsd %xmm3, -504(%rbp)
    movsd   -400(%rbp), %xmm3; movsd %xmm3, -512(%rbp)
    movsd   -408(%rbp), %xmm3; movsd %xmm3, -520(%rbp)
    jmp     .Lriemann_done
.Lhll_sl_not_pos:
    movsd   -328(%rbp), %xmm3
    ucomisd %xmm3, CONST_0_0(%rip)
    jae     .Lhll_sr_not_neg
    movsd   -456(%rbp), %xmm3; movsd %xmm3, -488(%rbp)
    movsd   -464(%rbp), %xmm3; movsd %xmm3, -496(%rbp)
    movsd   -472(%rbp), %xmm3; movsd %xmm3, -504(%rbp)
    movsd   -480(%rbp), %xmm3; movsd %xmm3, -512(%rbp)
    movsd   -488(%rbp), %xmm3; movsd %xmm3, -520(%rbp)
    jmp     .Lriemann_done
.Lhll_sr_not_neg:
    movsd   -328(%rbp), %xmm3
    movsd   -320(%rbp), %xmm4
    subsd   %xmm4, %xmm3
    movsd   %xmm3, -496(%rbp)
    xorl    %eax, %eax
    movl    %eax, -192(%rbp)
.Lhll_loop_v:
    cmpl    $5, -192(%rbp)
    jge     .Lriemann_done
    movl    -192(%rbp), %eax
    leaq    -376(%rbp,%rax,8), %r8
    leaq    -456(%rbp,%rax,8), %r9
    leaq    -336(%rbp,%rax,8), %r10
    leaq    -416(%rbp,%rax,8), %r11
    leaq    -488(%rbp,%rax,8), %r12
    movsd   (%r8), %xmm3
    movsd   (%r9), %xmm4
    movsd   (%r10), %xmm5
    movsd   (%r11), %xmm6
    movsd   -328(%rbp), %xmm7
    movsd   -320(%rbp), %xmm8
    mulsd   %xmm7, %xmm3
    mulsd   %xmm8, %xmm4
    subsd   %xmm4, %xmm3
    movapd  %xmm6, %xmm4
    subsd   %xmm5, %xmm4
    mulsd   %xmm7, %xmm4
    mulsd   %xmm8, %xmm4
    addsd   %xmm4, %xmm3
    movsd   -496(%rbp), %xmm4
    divsd   %xmm4, %xmm3
    movsd   %xmm3, (%r12)
    incl    -192(%rbp)
    jmp     .Lhll_loop_v

.Lnot_hll:
    movsd   -320(%rbp), %xmm3
    ucomisd %xmm3, CONST_0_0(%rip)
    jb      .Lsl_neg
    movsd   -376(%rbp), %xmm3; movsd %xmm3, -488(%rbp)
    movsd   -384(%rbp), %xmm3; movsd %xmm3, -496(%rbp)
    movsd   -392(%rbp), %xmm3; movsd %xmm3, -504(%rbp)
    movsd   -400(%rbp), %xmm3; movsd %xmm3, -512(%rbp)
    movsd   -408(%rbp), %xmm3; movsd %xmm3, -520(%rbp)
    jmp     .Lriemann_done

.Lsl_neg:
    movsd   -424(%rbp), %xmm3
    movsd   -328(%rbp), %xmm4
    movsd   -104(%rbp), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm4, %xmm3
    movsd   -344(%rbp), %xmm4
    movsd   -320(%rbp), %xmm5
    movsd   -48(%rbp), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm5, %xmm4
    subsd   %xmm4, %xmm3
    movsd   -24(%rbp), %xmm4
    addsd   %xmm4, %xmm3
    movsd   -80(%rbp), %xmm4
    subsd   %xmm4, %xmm3

    movsd   -112(%rbp), %xmm4
    movsd   -328(%rbp), %xmm5
    movsd   -104(%rbp), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm5, %xmm4
    movsd   -56(%rbp), %xmm5
    movsd   -320(%rbp), %xmm6
    movsd   -48(%rbp), %xmm7
    subsd   %xmm7, %xmm6
    mulsd   %xmm6, %xmm5
    subsd   %xmm5, %xmm4
    divsd   %xmm4, %xmm3
    movsd   %xmm3, -504(%rbp)

    movsd   -320(%rbp), %xmm3
    movsd   -48(%rbp), %xmm4
    subsd   %xmm4, %xmm3
    movsd   %xmm3, -512(%rbp)
    movsd   -320(%rbp), %xmm3
    movsd   -504(%rbp), %xmm4
    subsd   %xmm4, %xmm3
    movsd   %xmm3, -520(%rbp)

    movsd   -328(%rbp), %xmm3
    movsd   -104(%rbp), %xmm4
    subsd   %xmm4, %xmm3
    movsd   %xmm3, -528(%rbp)
    movsd   -328(%rbp), %xmm3
    movsd   -504(%rbp), %xmm4
    subsd   %xmm4, %xmm3
    movsd   %xmm3, -536(%rbp)

    movsd   -56(%rbp), %xmm3
    mulsd   -512(%rbp), %xmm3
    movsd   -504(%rbp), %xmm4
    movsd   -48(%rbp), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm4, %xmm3
    movsd   -24(%rbp), %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, -544(%rbp)

    movsd   -504(%rbp), %xmm3
    ucomisd %xmm3, CONST_0_0(%rip)
    jb      .Lqs_neg

    movsd   -320(%rbp), %xmm3
    movsd   %xmm3, -552(%rbp)
    movsd   -336(%rbp), %xmm3
    mulsd   -512(%rbp), %xmm3
    divsd   -520(%rbp), %xmm3
    movsd   %xmm3, -560(%rbp)
    movsd   -504(%rbp), %xmm3
    mulsd   -560(%rbp), %xmm3
    movsd   %xmm3, -568(%rbp)
    movsd   -352(%rbp), %xmm3
    mulsd   -512(%rbp), %xmm3
    divsd   -520(%rbp), %xmm3
    movsd   %xmm3, -576(%rbp)
    movsd   -360(%rbp), %xmm3
    mulsd   -512(%rbp), %xmm3
    divsd   -520(%rbp), %xmm3
    movsd   %xmm3, -584(%rbp)
    movsd   -368(%rbp), %xmm3
    mulsd   -512(%rbp), %xmm3
    divsd   -520(%rbp), %xmm3
    movsd   -544(%rbp), %xmm4
    mulsd   -504(%rbp), %xmm4
    movsd   -24(%rbp), %xmm5
    mulsd   -48(%rbp), %xmm5
    subsd   %xmm5, %xmm4
    divsd   -520(%rbp), %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, -592(%rbp)

    xorl    %eax, %eax
    movl    %eax, -192(%rbp)
.Lriemann_loop_v1:
    cmpl    $5, -192(%rbp)
    jge     .Lriemann_done
    movl    -192(%rbp), %eax
    leaq    -376(%rbp,%rax,8), %r8
    leaq    -336(%rbp,%rax,8), %r9
    leaq    -560(%rbp,%rax,8), %r10
    leaq    -488(%rbp,%rax,8), %r11
    movsd   (%r8), %xmm3
    movsd   (%r9), %xmm4
    movsd   (%r10), %xmm5
    subsd   %xmm4, %xmm5
    mulsd   -552(%rbp), %xmm5
    addsd   %xmm5, %xmm3
    movsd   %xmm3, (%r11)
    incl    -192(%rbp)
    jmp     .Lriemann_loop_v1

.Lqs_neg:
    movsd   -328(%rbp), %xmm3
    ucomisd %xmm3, CONST_0_0(%rip)
    jb      .Lsr_neg
    movsd   -328(%rbp), %xmm3
    movsd   %xmm3, -552(%rbp)
    movsd   -416(%rbp), %xmm3
    mulsd   -528(%rbp), %xmm3
    divsd   -536(%rbp), %xmm3
    movsd   %xmm3, -560(%rbp)
    movsd   -504(%rbp), %xmm3
    mulsd   -560(%rbp), %xmm3
    movsd   %xmm3, -568(%rbp)
    movsd   -432(%rbp), %xmm3
    mulsd   -528(%rbp), %xmm3
    divsd   -536(%rbp), %xmm3
    movsd   %xmm3, -576(%rbp)
    movsd   -440(%rbp), %xmm3
    mulsd   -528(%rbp), %xmm3
    divsd   -536(%rbp), %xmm3
    movsd   %xmm3, -584(%rbp)
    movsd   -448(%rbp), %xmm3
    mulsd   -528(%rbp), %xmm3
    divsd   -536(%rbp), %xmm3
    movsd   -544(%rbp), %xmm4
    mulsd   -504(%rbp), %xmm4
    movsd   -80(%rbp), %xmm5
    mulsd   -104(%rbp), %xmm5
    subsd   %xmm5, %xmm4
    divsd   -536(%rbp), %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, -592(%rbp)

    xorl    %eax, %eax
    movl    %eax, -192(%rbp)
.Lriemann_loop_v2:
    cmpl    $5, -192(%rbp)
    jge     .Lriemann_done
    movl    -192(%rbp), %eax
    leaq    -456(%rbp,%rax,8), %r8
    leaq    -416(%rbp,%rax,8), %r9
    leaq    -560(%rbp,%rax,8), %r10
    leaq    -488(%rbp,%rax,8), %r11
    movsd   (%r8), %xmm3
    movsd   (%r9), %xmm4
    movsd   (%r10), %xmm5
    subsd   %xmm4, %xmm5
    mulsd   -552(%rbp), %xmm5
    addsd   %xmm5, %xmm3
    movsd   %xmm3, (%r11)
    incl    -192(%rbp)
    jmp     .Lriemann_loop_v2

.Lsr_neg:
    movsd   -456(%rbp), %xmm3; movsd %xmm3, -488(%rbp)
    movsd   -464(%rbp), %xmm3; movsd %xmm3, -496(%rbp)
    movsd   -472(%rbp), %xmm3; movsd %xmm3, -504(%rbp)
    movsd   -480(%rbp), %xmm3; movsd %xmm3, -512(%rbp)
    movsd   -488(%rbp), %xmm3; movsd %xmm3, -520(%rbp)

.Lriemann_done:
    movq    %r9, %rax
    movq    %rax, %rcx
    addq    $3, %rcx
    imulq   $56, %rcx
    addq    %r13, %rcx
    movq    %rax, %rdx
    addq    $4, %rdx
    imulq   $56, %rdx
    addq    %r13, %rdx

    movsd   8(%rcx), %xmm3
    movsd   8(%rdx), %xmm4
    subsd   %xmm3, %xmm4
    mulsd   CONST_m1_0(%rip), %xmm4
    ucomisd %xmm4, CONST_0_0(%rip)
    jbe     .Lavisc_zero
    movsd   -224(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    jmp     .Lavisc_done
.Lavisc_zero:
    movsd   CONST_0_0(%rip), %xmm4
.Lavisc_done:
    movsd   %xmm4, -600(%rbp)

    movsd   (%rcx), %xmm3
    movsd   8(%rcx), %xmm5
    movsd   16(%rcx), %xmm6
    movsd   24(%rcx), %xmm7
    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   %xmm7, %xmm7
    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5
    mulsd   CONST_0_5(%rip), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   56(%rcx), %xmm3
    addsd   %xmm3, %xmm5
    movsd   %xmm5, -608(%rbp)

    movsd   (%rdx), %xmm3
    movsd   8(%rdx), %xmm5
    movsd   16(%rdx), %xmm6
    movsd   24(%rdx), %xmm7
    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   %xmm7, %xmm7
    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5
    mulsd   CONST_0_5(%rip), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   56(%rdx), %xmm3
    addsd   %xmm3, %xmm5
    movsd   %xmm5, -616(%rbp)

    movsd   -600(%rbp), %xmm3
    movsd   (%rcx), %xmm4
    movsd   (%rdx), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   -488(%rbp), %xmm3
    addsd   %xmm4, %xmm3
    movsd   %xmm3, -488(%rbp)

    movsd   (%rcx), %xmm3
    mulsd   8(%rcx), %xmm3
    movsd   (%rdx), %xmm4
    mulsd   8(%rdx), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   -600(%rbp), %xmm3
    movsd   -496(%rbp), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, -496(%rbp)

    movsd   (%rcx), %xmm3
    mulsd   16(%rcx), %xmm3
    movsd   (%rdx), %xmm4
    mulsd   16(%rdx), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   -600(%rbp), %xmm3
    movsd   -504(%rbp), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, -504(%rbp)

    movsd   (%rcx), %xmm3
    mulsd   24(%rcx), %xmm3
    movsd   (%rdx), %xmm4
    mulsd   24(%rdx), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   -600(%rbp), %xmm3
    movsd   -512(%rbp), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, -512(%rbp)

    movsd   -608(%rbp), %xmm3
    subsd   -616(%rbp), %xmm3
    mulsd   -600(%rbp), %xmm3
    movsd   -520(%rbp), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, -520(%rbp)

    movq    %r9, %rax
    imulq   $40, %rax
    addq    %r15, %rax
    movsd   -488(%rbp), %xmm3; movsd %xmm3, (%rax)
    movsd   -496(%rbp), %xmm3; movsd %xmm3, 8(%rax)
    movsd   -504(%rbp), %xmm3; movsd %xmm3, 16(%rax)
    movsd   -512(%rbp), %xmm3; movsd %xmm3, 24(%rax)
    movsd   -520(%rbp), %xmm3; movsd %xmm3, 32(%rax)

.Lskip_riemann:
    movaps  -168(%rbp), %xmm0; movaps %xmm0, -56(%rbp)
    movaps  -152(%rbp), %xmm0; movaps %xmm0, -40(%rbp)
    movsd   -136(%rbp), %xmm0; movsd %xmm0, -24(%rbp)
    movsd   -128(%rbp), %xmm0; movsd %xmm0, -16(%rbp)
    movsd   -120(%rbp), %xmm0; movsd %xmm0, -8(%rbp)

    incq    %r9
    jmp     .Lloop_test

.Lloop_end:
    addq    $2048, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spark_faceflux, .-spark_faceflux
