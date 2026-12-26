.globl spark_faceflux

.data
.align 8
c0p1: .double 0.1
c0p3: .double 0.3
c0p6: .double 0.6
c0p25: .double 0.25
c0p5: .double 0.5
c0p75: .double 0.75
c0p85: .double 0.85
c1p0: .double 1.0
c1p083333: .double 1.083333333333333
c0p166667: .double 0.166666666666667
c0p333333: .double 0.333333333333333
c0p833333: .double 0.833333333333333
c1p166667: .double 1.166666666666667
eta_const: .double 1e-99
eps_beta: .double 1e-36

.text
.align 16

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbx
    
    sub $1024, %rsp
    
    mov %rdi, %r12      # n
    mov %rsi, %r13      # q
    mov %rdx, %r14      # shock
    mov %rcx, %r15      # hybrid
    mov %r8, %rbx       # flux
    
    movsd %xmm0, (%rsp)      # tiny
    movsd %xmm1, 8(%rsp)     # smalldens
    movsd %xmm2, 16(%rsp)    # smallpres
    movsd %xmm3, 24(%rsp)    # cvisc
    
    xor %r10, %r10
    
.Lface_loop:
    cmp %r12, %r10
    jg .Ldone
    
    mov %r10, %r11
    dec %r11
    
    # Load cell A (f-1)
    mov %r11, %rax
    add $4, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm4
    movsd 8(%r13,%rax), %xmm5
    movsd 16(%r13,%rax), %xmm6
    movsd 24(%r13,%rax), %xmm7
    movsd 32(%r13,%rax), %xmm8
    movsd 40(%r13,%rax), %xmm9
    movsd 48(%r13,%rax), %xmm10
    
    # Load cell B (f)
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm11
    movsd 8(%r13,%rax), %xmm12
    movsd 16(%r13,%rax), %xmm13
    movsd 24(%r13,%rax), %xmm14
    movsd 32(%r13,%rax), %xmm15
    movsd 40(%r13,%rax), %xmm0
    movsd 48(%r13,%rax), %xmm1
    
    # Save unreconstructed cells for viscosity
    movsd %xmm4, -80(%rbp)
    movsd %xmm5, -88(%rbp)
    movsd %xmm6, -96(%rbp)
    movsd %xmm7, -104(%rbp)
    movsd %xmm11, -112(%rbp)
    movsd %xmm12, -120(%rbp)
    movsd %xmm10, -128(%rbp)
    movsd %xmm1, -136(%rbp)
    
    # For reconstruction: use cell averages for now (simplified)
    # Left state = cell A, Right state = cell B
    
    # Apply floors
    movsd 8(%rsp), %xmm2
    maxsd %xmm2, %xmm4
    maxsd %xmm2, %xmm11
    
    movsd 16(%rsp), %xmm2
    maxsd %xmm2, %xmm8
    maxsd %xmm2, %xmm15
    
    # Check for tiny
    xorpd %xmm2, %xmm2
    movsd (%rsp), %xmm3
    
    comisd %xmm2, %xmm4
    jbe .Lzero_flux
    comisd %xmm3, %xmm4
    jbe .Lzero_flux
    comisd %xmm2, %xmm8
    jbe .Lzero_flux
    comisd %xmm3, %xmm8
    jbe .Lzero_flux
    comisd %xmm2, %xmm11
    jbe .Lzero_flux
    comisd %xmm3, %xmm11
    jbe .Lzero_flux
    comisd %xmm2, %xmm15
    jbe .Lzero_flux
    comisd %xmm3, %xmm15
    jbe .Lzero_flux
    
    # Compute sound speeds: c = sqrt(gamma * p / rho)
    movsd %xmm9, %xmm2
    mulsd %xmm8, %xmm2
    divsd %xmm4, %xmm2
    sqrtsd %xmm2, %xmm2
    movsd %xmm2, -144(%rbp)
    
    movsd %xmm0, %xmm2
    mulsd %xmm15, %xmm2
    divsd %xmm11, %xmm2
    sqrtsd %xmm2, %xmm2
    movsd %xmm2, -152(%rbp)
    
    # Wave speeds
    movsd -144(%rbp), %xmm2
    movsd %xmm5, %xmm3
    subsd %xmm2, %xmm3
    movsd -152(%rbp), %xmm2
    movsd %xmm12, %xmm10
    subsd %xmm2, %xmm10
    minsd %xmm10, %xmm3
    movsd %xmm3, -160(%rbp)
    
    movsd -144(%rbp), %xmm2
    movsd %xmm5, %xmm3
    addsd %xmm2, %xmm3
    movsd -152(%rbp), %xmm2
    movsd %xmm12, %xmm10
    addsd %xmm2, %xmm10
    maxsd %xmm10, %xmm3
    movsd %xmm3, -168(%rbp)
    
    # Compute HLLC flux
    movsd -160(%rbp), %xmm2
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm2
    jle .Lhllc_check_sr
    
    # S_L >= 0: use F_L
    movsd %xmm4, %xmm2
    mulsd %xmm5, %xmm2
    movsd %xmm2, -176(%rbp)
    movsd %xmm2, %xmm3
    mulsd %xmm5, %xmm3
    addsd %xmm8, %xmm3
    movsd %xmm3, -184(%rbp)
    movsd %xmm2, %xmm3
    mulsd %xmm6, %xmm3
    movsd %xmm3, -192(%rbp)
    movsd %xmm2, %xmm3
    mulsd %xmm7, %xmm3
    movsd %xmm3, -200(%rbp)
    movsd %xmm5, %xmm3
    mulsd %xmm5, %xmm3
    movsd %xmm6, %xmm10
    mulsd %xmm6, %xmm10
    addsd %xmm10, %xmm3
    movsd %xmm7, %xmm10
    mulsd %xmm7, %xmm10
    addsd %xmm10, %xmm3
    movsd c0p5(%rip), %xmm10
    mulsd %xmm3, %xmm10
    mulsd %xmm4, %xmm10
    addsd %xmm10, %xmm10
    addsd %xmm8, %xmm10
    movsd %xmm2, %xmm3
    mulsd %xmm10, %xmm3
    movsd %xmm3, -208(%rbp)
    jmp .Lstore_flux
    
.Lhllc_check_sr:
    movsd -168(%rbp), %xmm2
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm2
    jge .Lhllc_middle
    
    # S_R < 0: use F_R
    movsd %xmm11, %xmm2
    mulsd %xmm12, %xmm2
    movsd %xmm2, -176(%rbp)
    movsd %xmm2, %xmm3
    mulsd %xmm12, %xmm3
    addsd %xmm15, %xmm3
    movsd %xmm3, -184(%rbp)
    movsd %xmm2, %xmm3
    mulsd %xmm13, %xmm3
    movsd %xmm3, -192(%rbp)
    movsd %xmm2, %xmm3
    mulsd %xmm14, %xmm3
    movsd %xmm3, -200(%rbp)
    movsd %xmm12, %xmm3
    mulsd %xmm12, %xmm3
    movsd %xmm13, %xmm10
    mulsd %xmm13, %xmm10
    addsd %xmm10, %xmm3
    movsd %xmm14, %xmm10
    mulsd %xmm14, %xmm10
    addsd %xmm10, %xmm3
    movsd c0p5(%rip), %xmm10
    mulsd %xmm3, %xmm10
    mulsd %xmm11, %xmm10
    addsd %xmm10, %xmm10
    addsd %xmm15, %xmm10
    movsd %xmm2, %xmm3
    mulsd %xmm10, %xmm3
    movsd %xmm3, -208(%rbp)
    jmp .Lstore_flux
    
.Lhllc_middle:
    # Compute q* and intermediate state
    movsd %xmm4, %xmm2
    mulsd %xmm5, %xmm2
    movsd %xmm11, %xmm3
    mulsd %xmm12, %xmm3
    movsd -168(%rbp), %xmm10
    subsd %xmm12, %xmm10
    movsd -160(%rbp), %xmm0
    subsd %xmm5, %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm10, %xmm1
    movsd %xmm4, %xmm10
    mulsd %xmm0, %xmm10
    movsd %xmm3, %xmm0
    subsd %xmm10, %xmm0
    movsd %xmm8, %xmm10
    subsd %xmm15, %xmm10
    addsd %xmm10, %xmm0
    movsd %xmm1, %xmm10
    subsd %xmm3, %xmm10
    comisd %xmm10, %xmm0
    jle .Lhllc_denom_ok
    movsd %xmm0, %xmm10
.Lhllc_denom_ok:
    movsd %xmm10, -216(%rbp)
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm10
    je .Lstore_flux_zero
    divsd %xmm10, %xmm0
    movsd %xmm0, %xmm0
    
    # Use F_L with star correction
    movsd %xmm4, %xmm2
    mulsd %xmm5, %xmm2
    movsd %xmm2, -176(%rbp)
    movsd %xmm2, %xmm3
    mulsd %xmm5, %xmm3
    addsd %xmm8, %xmm3
    movsd %xmm3, -184(%rbp)
    movsd %xmm2, %xmm3
    mulsd %xmm6, %xmm3
    movsd %xmm3, -192(%rbp)
    movsd %xmm2, %xmm3
    mulsd %xmm7, %xmm3
    movsd %xmm3, -200(%rbp)
    movsd %xmm5, %xmm3
    mulsd %xmm5, %xmm3
    movsd %xmm6, %xmm10
    mulsd %xmm6, %xmm10
    addsd %xmm10, %xmm3
    movsd %xmm7, %xmm10
    mulsd %xmm7, %xmm10
    addsd %xmm10, %xmm3
    movsd c0p5(%rip), %xmm10
    mulsd %xmm3, %xmm10
    mulsd %xmm4, %xmm10
    addsd %xmm10, %xmm10
    addsd %xmm8, %xmm10
    movsd %xmm2, %xmm3
    mulsd %xmm10, %xmm3
    movsd %xmm3, -208(%rbp)
    
.Lstore_flux:
    # Load flux values
    movsd -176(%rbp), %xmm4
    movsd -184(%rbp), %xmm5
    movsd -192(%rbp), %xmm6
    movsd -200(%rbp), %xmm7
    movsd -208(%rbp), %xmm8
    
    jmp .Ladd_viscosity
    
.Lstore_flux_zero:
    xorpd %xmm4, %xmm4
    xorpd %xmm5, %xmm5
    xorpd %xmm6, %xmm6
    xorpd %xmm7, %xmm7
    xorpd %xmm8, %xmm8
    
.Ladd_viscosity:
    # Add artificial viscosity
    movsd -88(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    subsd %xmm1, %xmm0
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jle .Lno_visc
    
    movsd 24(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    
    movsd -80(%rbp), %xmm0
    movsd %xmm0, %xmm3
    mulsd %xmm0, %xmm3
    movsd -96(%rbp), %xmm0
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm3
    movsd -104(%rbp), %xmm0
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm3
    movsd c0p5(%rip), %xmm0
    mulsd %xmm3, %xmm0
    mulsd -80(%rbp), %xmm0
    addsd %xmm0, %xmm0
    addsd -128(%rbp), %xmm0
    
    addsd %xmm2, %xmm4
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
    mov %rbx, %r8
    mov %r10, %rax
    imul $40, %rax
    
    movsd %xmm4, (%r8,%rax)
    movsd %xmm5, 8(%r8,%rax)
    movsd %xmm6, 16(%r8,%rax)
    movsd %xmm7, 24(%r8,%rax)
    movsd %xmm8, 32(%r8,%rax)
    
    inc %r10
    jmp .Lface_loop
    
.Lzero_flux:
    xorpd %xmm0, %xmm0
    mov %rbx, %r8
    mov %r10, %rax
    imul $40, %rax
    
    movsd %xmm0, (%r8,%rax)
    movsd %xmm0, 8(%r8,%rax)
    movsd %xmm0, 16(%r8,%rax)
    movsd %xmm0, 24(%r8,%rax)
    movsd %xmm0, 32(%r8,%rax)
    
    inc %r10
    jmp .Lface_loop
    
.Ldone:
    add $1024, %rsp
    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    leave
    ret
