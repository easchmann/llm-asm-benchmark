.globl ni_faceflux

.section .rodata
.align 8
c_1_3: .double 0.333333333333333333
c_7_6: .double 1.166666666666666667
c_11_6: .double 1.833333333333333333
c_1_6: .double 0.166666666666666667
c_5_6: .double 0.833333333333333333
c_1_2: .double 0.5
c_13_12: .double 1.083333333333333333
c_1_4: .double 0.25
eta_val: .double 1.0e-99
eps_val: .double 1.0e-36
p0_85: .double 0.85
p0_75: .double 0.75
p0_25: .double 0.25
p0_1: .double 0.1
g_pos: .double 0.1, 0.6, 0.3
g_neg: .double 0.3, 0.6, 0.1

.text

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $16384, %rsp
    
    mov %rdi, -8(%rbp)
    mov %rsi, -16(%rbp)
    mov %rdx, -24(%rbp)
    mov %rcx, -32(%rbp)
    movsd %xmm0, -40(%rbp)
    movsd %xmm1, -48(%rbp)
    movsd %xmm2, -56(%rbp)
    movsd %xmm3, -64(%rbp)
    mov 16(%rbp), %rax
    mov %rax, -72(%rbp)
    
    mov -8(%rbp), %r11
    
    xor %r10, %r10
.loop_f:
    cmp %r11, %r10
    jg .done_all
    
    mov %r10, %r8
    dec %r8
    mov %r10, %r9
    
    mov -16(%rbp), %rsi
    
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%rsi,%rax), %xmm4
    movsd 8(%rsi,%rax), %xmm5
    movsd 16(%rsi,%rax), %xmm6
    movsd 24(%rsi,%rax), %xmm7
    movsd 32(%rsi,%rax), %xmm8
    movsd 40(%rsi,%rax), %xmm9
    movsd 48(%rsi,%rax), %xmm10
    
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%rsi,%rax), %xmm11
    movsd 8(%rsi,%rax), %xmm12
    movsd 16(%rsi,%rax), %xmm13
    movsd 24(%rsi,%rax), %xmm14
    movsd 32(%rsi,%rax), %xmm15
    movsd 40(%rsi,%rax), %xmm0
    movsd %xmm0, -88(%rbp)
    movsd 48(%rsi,%rax), %xmm0
    movsd %xmm0, -96(%rbp)
    
    movsd -48(%rbp), %xmm0
    ucomisd %xmm0, %xmm4
    jbe .rho_a_ok
    movsd %xmm0, %xmm4
.rho_a_ok:
    ucomisd %xmm0, %xmm11
    jbe .rho_b_ok
    movsd %xmm0, %xmm11
.rho_b_ok:
    
    movsd -56(%rbp), %xmm0
    ucomisd %xmm0, %xmm8
    jbe .p_a_ok
    movsd %xmm0, %xmm8
.p_a_ok:
    ucomisd %xmm0, %xmm15
    jbe .p_b_ok
    movsd %xmm0, %xmm15
.p_b_ok:
    
    movsd -40(%rbp), %xmm0
    ucomisd %xmm0, %xmm4
    jna .zero_flux
    ucomisd %xmm0, %xmm11
    jna .zero_flux
    ucomisd %xmm0, %xmm8
    jna .zero_flux
    ucomisd %xmm0, %xmm15
    jna .zero_flux
    
    movsd %xmm9, %xmm2
    mulsd %xmm8, %xmm2
    divsd %xmm4, %xmm2
    sqrtsd %xmm2, %xmm2
    movsd %xmm2, -104(%rbp)
    
    movsd -88(%rbp), %xmm2
    mulsd %xmm15, %xmm2
    divsd %xmm11, %xmm2
    sqrtsd %xmm2, %xmm2
    movsd %xmm2, -112(%rbp)
    
    movsd %xmm5, %xmm2
    subsd -104(%rbp), %xmm2
    movsd %xmm12, %xmm3
    subsd -112(%rbp), %xmm3
    ucomisd %xmm3, %xmm2
    jbe .sl_ok
    movsd %xmm3, %xmm2
.sl_ok:
    movsd %xmm2, -120(%rbp)
    
    movsd %xmm5, %xmm2
    addsd -104(%rbp), %xmm2
    movsd %xmm12, %xmm3
    addsd -112(%rbp), %xmm3
    ucomisd %xmm3, %xmm2
    jae .sr_ok
    movsd %xmm3, %xmm2
.sr_ok:
    movsd %xmm2, -128(%rbp)
    
    movsd -128(%rbp), %xmm2
    subsd %xmm12, %xmm2
    
    movsd -120(%rbp), %xmm3
    subsd %xmm5, %xmm3
    
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0
    mulsd %xmm2, %xmm0
    
    movsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1
    mulsd %xmm3, %xmm1
    
    subsd %xmm1, %xmm0
    addsd %xmm8, %xmm0
    subsd %xmm15, %xmm0
    movsd %xmm0, -136(%rbp)
    
    movsd %xmm11, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm4, %xmm1
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -144(%rbp)
    
    movsd -136(%rbp), %xmm0
    divsd -144(%rbp), %xmm0
    movsd %xmm0, -152(%rbp)
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, -160(%rbp)
    
    movsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm8, %xmm1
    movsd %xmm1, -168(%rbp)
    
    movsd -160(%rbp), %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm1, -176(%rbp)
    
    movsd -160(%rbp), %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm1, -184(%rbp)
    
    movsd %xmm5, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm6, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm7, %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm1
    mulsd c_1_2(%rip), %xmm1
    mulsd %xmm4, %xmm1
    addsd %xmm10, %xmm1
    movsd %xmm1, -200(%rbp)
    
    movsd -200(%rbp), %xmm2
    addsd %xmm8, %xmm2
    mulsd %xmm5, %xmm2
    movsd %xmm2, -192(%rbp)
    
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm0, -208(%rbp)
    
    movsd %xmm0, %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm15, %xmm1
    movsd %xmm1, -216(%rbp)
    
    movsd -208(%rbp), %xmm1
    mulsd %xmm13, %xmm1
    movsd %xmm1, -224(%rbp)
    
    movsd -208(%rbp), %xmm1
    mulsd %xmm14, %xmm1
    movsd %xmm1, -232(%rbp)
    
    movsd %xmm12, %xmm1
    mulsd %xmm12, %xmm1
    movsd %xmm13, %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm14, %xmm2
    mulsd %xmm14, %xmm2
    addsd %xmm2, %xmm1
    mulsd c_1_2(%rip), %xmm1
    mulsd %xmm11, %xmm1
    addsd -96(%rbp), %xmm1
    movsd %xmm1, -240(%rbp)
    
    movsd -240(%rbp), %xmm2
    addsd %xmm15, %xmm2
    mulsd %xmm12, %xmm2
    movsd %xmm2, -248(%rbp)
    
    movsd -120(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .use_fl
    
    movsd -152(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .use_fl_star_calc
    
    movsd -128(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .use_fr_star_calc
    
    jmp .use_fr
    
.use_fl:
    movsd -160(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)
    movsd -168(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)
    movsd -176(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)
    movsd -184(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, -288(%rbp)
    jmp .add_visc
    
.use_fl_star_calc:
    movsd -160(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)
    movsd -168(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)
    movsd -176(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)
    movsd -184(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, -288(%rbp)
    jmp .add_visc
    
.use_fr_star_calc:
    movsd -208(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)
    movsd -216(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)
    movsd -224(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)
    movsd -232(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)
    movsd -248(%rbp), %xmm0
    movsd %xmm0, -288(%rbp)
    jmp .add_visc
    
.use_fr:
    movsd -208(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)
    movsd -216(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)
    movsd -224(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)
    movsd -232(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)
    movsd -248(%rbp), %xmm0
    movsd %xmm0, -288(%rbp)
    
.add_visc:
    movsd -64(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .write_flux
    
    movsd %xmm5, %xmm1
    subsd %xmm12, %xmm1
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jae .nu_pos
    xorpd %xmm1, %xmm1
.nu_pos:
    mulsd %xmm0, %xmm1
    movsd %xmm1, -296(%rbp)
    
    movsd -256(%rbp), %xmm2
    movsd %xmm4, %xmm3
    subsd %xmm11, %xmm3
    mulsd -296(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -256(%rbp)
    
    movsd -264(%rbp), %xmm2
    movsd %xmm4, %xmm3
    mulsd %xmm5, %xmm3
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0
    subsd %xmm0, %xmm3
    mulsd -296(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -264(%rbp)
    
    movsd -272(%rbp), %xmm2
    movsd %xmm4, %xmm3
    mulsd %xmm6, %xmm3
    movsd %xmm11, %xmm0
    mulsd %xmm13, %xmm0
    subsd %xmm0, %xmm3
    mulsd -296(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -272(%rbp)
    
    movsd -280(%rbp), %xmm2
    movsd %xmm4, %xmm3
    mulsd %xmm7, %xmm3
    movsd %xmm11, %xmm0
    mulsd %xmm14, %xmm0
    subsd %xmm0, %xmm3
    mulsd -296(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -280(%rbp)
    
    movsd -288(%rbp), %xmm2
    movsd -200(%rbp), %xmm3
    movsd -240(%rbp), %xmm0
    subsd %xmm0, %xmm3
    mulsd -296(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -288(%rbp)
    
.write_flux:
    mov -72(%rbp), %rbx
    mov %r10, %rax
    imul $40, %rax
    
    movsd -256(%rbp), %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd -264(%rbp), %xmm0
    movsd %xmm0, 8(%rbx,%rax)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, 16(%rbx,%rax)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, 24(%rbx,%rax)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, 32(%rbx,%rax)
    
    inc %r10
    jmp .loop_f
    
.zero_flux:
    mov -72(%rbp), %rbx
    mov %r10, %rax
    imul $40, %rax
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
    inc %r10
    jmp .loop_f
    
.done_all:
    add $16384, %rsp
    pop %rbp
    ret
