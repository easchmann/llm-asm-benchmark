.globl spark_faceflux

.data
.align 8
eta_const: .double 1e-99
eps_beta: .double 1e-36
c0p1: .double 0.1
c0p3: .double 0.3
c0p6: .double 0.6
c1p0: .double 1.0
c0p5: .double 0.5
c0p25: .double 0.25
c0p75: .double 0.75
c0p85: .double 0.85
c1p083333: .double 1.083333333333333
c0p166667: .double 0.166666666666667
c0p333333: .double 0.333333333333333
c0p833333: .double 0.833333333333333
c1p833333: .double 1.833333333333333
c1p166667: .double 1.166666666666667

.text
.align 16

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $3072, %rsp
    
    mov %rdi, -8(%rbp)     # n
    mov %rsi, -16(%rbp)    # q
    mov %rdx, -24(%rbp)    # shock
    mov %rcx, -32(%rbp)    # hybrid
    mov %r8, -40(%rbp)     # flux
    movsd %xmm0, -48(%rbp) # tiny
    movsd %xmm1, -56(%rbp) # smalldens
    movsd %xmm2, -64(%rbp) # smallpres
    movsd %xmm3, -72(%rbp) # cvisc
    
    mov -8(%rbp), %r13
    xor %r9, %r9
    
.Lface_loop:
    cmp %r13, %r9
    jg .Ldone
    
    mov %r9, %r10
    sub $1, %r10
    mov %r9, %r11
    
    mov -16(%rbp), %rsi
    mov -24(%rbp), %rdx
    mov -40(%rbp), %r8
    
    # Load cell A state (f-1)
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    
    movsd (%rsi,%rax), %xmm4
    movsd 8(%rsi,%rax), %xmm5
    movsd 16(%rsi,%rax), %xmm6
    movsd 24(%rsi,%rax), %xmm7
    movsd 32(%rsi,%rax), %xmm8
    movsd 40(%rsi,%rax), %xmm9
    movsd 48(%rsi,%rax), %xmm10
    
    # Load cell B state (f)
    mov %r11, %rax
    add $4, %rax
    imul $56, %rax
    
    movsd (%rsi,%rax), %xmm11
    movsd 8(%rsi,%rax), %xmm12
    movsd 16(%rsi,%rax), %xmm13
    movsd 24(%rsi,%rax), %xmm14
    movsd 32(%rsi,%rax), %xmm15
    movsd 40(%rsi,%rax), %xmm0
    movsd 48(%rsi,%rax), %xmm1
    
    # Save for viscosity later
    movsd %xmm4, -80(%rbp)
    movsd %xmm5, -88(%rbp)
    movsd %xmm6, -96(%rbp)
    movsd %xmm7, -104(%rbp)
    movsd %xmm8, -112(%rbp)
    movsd %xmm10, -120(%rbp)
    movsd %xmm11, -128(%rbp)
    movsd %xmm12, -136(%rbp)
    movsd %xmm13, -144(%rbp)
    movsd %xmm14, -152(%rbp)
    movsd %xmm15, -160(%rbp)
    movsd %xmm1, -168(%rbp)
    
    # Apply floors to face states
    movsd -56(%rbp), %xmm2
    maxsd %xmm2, %xmm4
    maxsd %xmm2, %xmm11
    
    movsd -64(%rbp), %xmm2
    maxsd %xmm2, %xmm8
    movsd %xmm15, %xmm3
    maxsd %xmm2, %xmm3
    movsd %xmm3, %xmm15
    
    # Check for zero density or pressure
    movsd -48(%rbp), %xmm2
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm4
    jle .Lzero_flux
    comisd %xmm2, %xmm4
    jle .Lzero_flux
    comisd %xmm3, %xmm8
    jle .Lzero_flux
    comisd %xmm2, %xmm8
    jle .Lzero_flux
    comisd %xmm3, %xmm11
    jle .Lzero_flux
    comisd %xmm2, %xmm11
    jle .Lzero_flux
    comisd %xmm3, %xmm15
    jle .Lzero_flux
    comisd %xmm2, %xmm15
    jle .Lzero_flux
    
    # Compute sound speeds
    movsd %xmm9, %xmm2
    mulsd %xmm8, %xmm2
    divsd %xmm4, %xmm2
    sqrtsd %xmm2, %xmm2
    
    movsd %xmm0, %xmm3
    mulsd %xmm15, %xmm3
    divsd %xmm11, %xmm3
    sqrtsd %xmm3, %xmm3
    
    # Wave speeds
    movsd %xmm5, %xmm14
    subsd %xmm2, %xmm14
    movsd %xmm12, %xmm0
    subsd %xmm3, %xmm0
    comisd %xmm0, %xmm14
    jle .Lcomisd1
    movsd %xmm14, %xmm0
.Lcomisd1:
    movsd %xmm0, -176(%rbp)
    
    movsd %xmm5, %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm12, %xmm2
    addsd %xmm3, %xmm2
    comisd %xmm0, %xmm2
    jle .Lcomisd2
    movsd %xmm2, %xmm0
.Lcomisd2:
    movsd %xmm0, -184(%rbp)
    
    # Compute HLLC flux
    movsd -176(%rbp), %xmm14
    movsd -184(%rbp), %xmm0
    
    # Compute q*
    movsd %xmm4, %xmm2
    mulsd %xmm5, %xmm2
    movsd %xmm11, %xmm3
    mulsd %xmm12, %xmm3
    
    movsd %xmm0, %xmm6
    subsd %xmm12, %xmm6
    movsd %xmm14, %xmm7
    subsd %xmm5, %xmm7
    
    movsd %xmm11, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm4, %xmm2
    mulsd %xmm7, %xmm2
    movsd %xmm3, %xmm6
    subsd %xmm2, %xmm6
    movsd %xmm8, %xmm2
    subsd %xmm15, %xmm2
    addsd %xmm2, %xmm6
    
    movsd %xmm1, %xmm2
    subsd %xmm3, %xmm2
    movsd %xmm2, -192(%rbp)
    
    comisd %xmm2, %xmm6
    jle .Lhllc_denom
    movsd %xmm6, %xmm2
.Lhllc_denom:
    movsd %xmm2, -200(%rbp)
    
    movsd -200(%rbp), %xmm3
    xorpd %xmm2, %xmm2
    comisd %xmm3, %xmm2
    je .Lzero_flux
    
    movsd %xmm6, %xmm2
    divsd %xmm3, %xmm2
    movsd %xmm2, -208(%rbp)
    
    # Check wave configuration and compute appropriate flux
    xorpd %xmm2, %xmm2
    movsd -176(%rbp), %xmm3
    comisd %xmm3, %xmm2
    jle .Lcheck_sr
    
    # S_L >= 0: use F_L
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    
    movsd %xmm6, -216(%rbp)
    
    movsd %xmm6, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm8, %xmm1
    movsd %xmm1, -224(%rbp)
    
    movsd %xmm6, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm7, %xmm2
    movsd %xmm6, %xmm3
    movsd %xmm0, %xmm0
    jmp .Lcompute_energy
    
.Lcheck_sr:
    xorpd %xmm2, %xmm2
    movsd -184(%rbp), %xmm3
    comisd %xmm2, %xmm3
    jge .Lhllc_star
    
    # S_R < 0: use F_R
    movsd %xmm11, %xmm6
    mulsd %xmm12, %xmm6
    
    movsd %xmm6, -216(%rbp)
    
    movsd %xmm6, %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm15, %xmm1
    movsd %xmm1, -224(%rbp)
    
    movsd %xmm6, %xmm1
    mulsd %xmm13, %xmm1
    movsd %xmm1, -232(%rbp)
    
    movsd %xmm6, %xmm1
    movsd %xmm14, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, -240(%rbp)
    
    movsd %xmm12, %xmm1
    mulsd %xmm12, %xmm1
    movsd %xmm13, %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm14, %xmm2
    mulsd %xmm14, %xmm2
    addsd %xmm2, %xmm1
    movsd c0p5(%rip), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm11, %xmm1
    mulsd %xmm2, %xmm1
    addsd -168(%rbp), %xmm1
    
    movsd %xmm6, %xmm2
    addsd %xmm15, %xmm2
    mulsd %xmm12, %xmm2
    movsd %xmm2, -248(%rbp)
    
    jmp .Lstore_flux_values
    
.Lhllc_star:
    # Star state configuration
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -216(%rbp)
    
    movsd %xmm6, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm8, %xmm1
    movsd %xmm1, -224(%rbp)
    
    movsd %xmm6, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm1, -232(%rbp)
    
    movsd %xmm6, %xmm1
    movsd %xmm7, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, -240(%rbp)
    
    movsd %xmm5, %xmm1
    movsd c0p5(%rip), %xmm2
    movsd %xmm1, %xmm0
    mulsd %xmm0, %xmm0
    movsd %xmm6, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm6, %xmm0
    mulsd %xmm6, %xmm0
    addsd %xmm0, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm10, %xmm3
    
    movsd %xmm6, %xmm2
    addsd %xmm8, %xmm2
    movsd %xmm5, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, -248(%rbp)
    
.Lstore_flux_values:
    movsd -216(%rbp), %xmm4
    movsd -224(%rbp), %xmm5
    movsd -232(%rbp), %xmm6
    movsd -240(%rbp), %xmm7
    movsd -248(%rbp), %xmm8
    
    jmp .Ladd_viscosity
    
.Lcompute_energy:
    movsd %xmm5, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm6, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm7, %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm1
    movsd c0p5(%rip), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm4, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm10, %xmm1
    
    movsd %xmm6, %xmm2
    addsd %xmm8, %xmm2
    movsd %xmm6, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, -248(%rbp)
    
    movsd -216(%rbp), %xmm4
    movsd -224(%rbp), %xmm5
    movsd -232(%rbp), %xmm6
    movsd -240(%rbp), %xmm7
    movsd %xmm0, %xmm8
    
.Ladd_viscosity:
    # Add artificial viscosity term
    movsd -88(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    subsd %xmm1, %xmm0
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jle .Lno_visc
    
    movsd -72(%rbp), %xmm2
    mulsd %xmm0, %xmm2
    
    movsd -80(%rbp), %xmm0
    movsd %xmm2, %xmm1
    movsd %xmm0, %xmm3
    mulsd %xmm0, %xmm3
    movsd -96(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm3
    movsd -104(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm3
    movsd c0p5(%rip), %xmm0
    mulsd %xmm3, %xmm0
    mulsd -80(%rbp), %xmm0
    addsd -120(%rbp), %xmm0
    
    addsd %xmm1, %xmm4
    
    movsd %xmm2, %xmm3
    movsd -88(%rbp), %xmm0
    mulsd %xmm3, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm0, %xmm5
    
    movsd %xmm2, %xmm3
    movsd -96(%rbp), %xmm0
    mulsd %xmm3, %xmm0
    addsd %xmm6, %xmm0
    movsd %xmm0, %xmm6
    
    movsd %xmm2, %xmm3
    movsd -104(%rbp), %xmm0
    mulsd %xmm3, %xmm0
    addsd %xmm7, %xmm0
    movsd %xmm0, %xmm7
    
    movsd %xmm2, %xmm3
    movsd %xmm0, %xmm0
    addsd %xmm8, %xmm0
    movsd %xmm0, %xmm8
    
.Lno_visc:
    mov -40(%rbp), %r8
    mov %r9, %rax
    imul $5, %rax
    
    movsd %xmm4, (%r8,%rax,8)
    movsd %xmm5, 8(%r8,%rax,8)
    movsd %xmm6, 16(%r8,%rax,8)
    movsd %xmm7, 24(%r8,%rax,8)
    movsd %xmm8, 32(%r8,%rax,8)
    
    inc %r9
    jmp .Lface_loop
    
.Lzero_flux:
    xorpd %xmm0, %xmm0
    mov -40(%rbp), %r8
    mov %r9, %rax
    imul $5, %rax
    
    movsd %xmm0, (%r8,%rax,8)
    movsd %xmm0, 8(%r8,%rax,8)
    movsd %xmm0, 16(%r8,%rax,8)
    movsd %xmm0, 24(%r8,%rax,8)
    movsd %xmm0, 32(%r8,%rax,8)
    
    inc %r9
    jmp .Lface_loop
    
.Ldone:
    leave
    ret
