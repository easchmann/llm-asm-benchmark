.globl ni_faceflux

.section .rodata
.align 8
c_inv3: .double 0.333333333333333333
c_7_6: .double 1.166666666666666667
c_11_6: .double 1.833333333333333333
c_inv6: .double 0.166666666666666667
c_5_6: .double 0.833333333333333333
c_inv2: .double 0.5
c_13_12: .double 1.083333333333333333
c_inv4: .double 0.25
c_3_4: .double 0.75
c_0_85: .double 0.85
c_0_75: .double 0.75
c_0_25: .double 0.25
c_0_1: .double 0.1
c_0_6: .double 0.6
c_0_3: .double 0.3
eta: .double 1.0e-99
eps36: .double 1.0e-36

.text

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $1024, %rsp
    
    # Arguments: rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8=flux
    
    mov %rdi, %r12          # n
    mov %rsi, %r13          # q
    mov %rdx, %r14          # shock
    mov %rcx, %r15w         # hybrid (32-bit)
    movsd %xmm0, -80(%rbp)  # tiny
    movsd %xmm1, -88(%rbp)  # smalldens
    movsd %xmm2, -96(%rbp)  # smallpres
    movsd %xmm3, -104(%rbp) # cvisc
    mov %r8, %rbx           # flux
    
    xor %r10, %r10          # f = 0
    
.loop_faces:
    cmp %r12, %r10
    jg .done
    
    # A = f - 1, B = f
    mov %r10, %r11
    dec %r11                # A
    
    # Load state for cell A
    lea (%r11, 3), %rax
    imul $56, %rax
    movsd (%r13, %rax), %xmm4   # rho_A
    movsd 8(%r13, %rax), %xmm5  # u_A
    movsd 16(%r13, %rax), %xmm6 # v_A
    movsd 24(%r13, %rax), %xmm7 # w_A
    movsd 32(%r13, %rax), %xmm8 # p_A
    movsd 40(%r13, %rax), %xmm9 # gamma_A
    movsd 48(%r13, %rax), %xmm10 # eps_A
    
    movsd %xmm4, -112(%rbp)
    movsd %xmm5, -120(%rbp)
    movsd %xmm6, -128(%rbp)
    movsd %xmm7, -136(%rbp)
    movsd %xmm8, -144(%rbp)
    movsd %xmm9, -152(%rbp)
    movsd %xmm10, -160(%rbp)
    
    # Load state for cell B
    lea (%r10, 3), %rax
    imul $56, %rax
    movsd (%r13, %rax), %xmm4
    movsd 8(%r13, %rax), %xmm5
    movsd 16(%r13, %rax), %xmm6
    movsd 24(%r13, %rax), %xmm7
    movsd 32(%r13, %rax), %xmm8
    movsd 40(%r13, %rax), %xmm9
    movsd 48(%r13, %rax), %xmm10
    
    movsd %xmm4, -168(%rbp)
    movsd %xmm5, -176(%rbp)
    movsd %xmm6, -184(%rbp)
    movsd %xmm7, -192(%rbp)
    movsd %xmm8, -200(%rbp)
    movsd %xmm9, -208(%rbp)
    movsd %xmm10, -216(%rbp)
    
    # Floor densities and pressures
    movsd -88(%rbp), %xmm0
    maxsd %xmm0, -112(%rbp)
    maxsd %xmm0, -168(%rbp)
    
    movsd -96(%rbp), %xmm0
    maxsd %xmm0, -144(%rbp)
    maxsd %xmm0, -200(%rbp)
    
    # Check for tiny density or pressure
    movsd -80(%rbp), %xmm0
    
    movsd -112(%rbp), %xmm1
    xorpd %xmm2, %xmm2
    ucomisd %xmm0, %xmm1
    jna .write_zero
    
    movsd -168(%rbp), %xmm1
    ucomisd %xmm0, %xmm1
    jna .write_zero
    
    movsd -144(%rbp), %xmm1
    ucomisd %xmm0, %xmm1
    jna .write_zero
    
    movsd -200(%rbp), %xmm1
    ucomisd %xmm0, %xmm1
    jna .write_zero
    
    # Compute sound speeds
    movsd -152(%rbp), %xmm0  # gamma_A
    movsd -144(%rbp), %xmm1  # p_A
    movsd -112(%rbp), %xmm2  # rho_A
    mulsd %xmm1, %xmm0
    divsd %xmm2, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -224(%rbp)  # c_A
    
    movsd -208(%rbp), %xmm0  # gamma_B
    movsd -200(%rbp), %xmm1  # p_B
    movsd -168(%rbp), %xmm2  # rho_B
    mulsd %xmm1, %xmm0
    divsd %xmm2, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -232(%rbp)  # c_B
    
    # Compute wavespeeds S_L and S_R
    movsd -120(%rbp), %xmm0  # u_A
    movsd -224(%rbp), %xmm1  # c_A
    subsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm2  # u_B
    movsd -232(%rbp), %xmm3  # c_B
    subsd %xmm3, %xmm2
    minsd %xmm2, %xmm0
    movsd %xmm0, -240(%rbp)  # S_L
    
    movsd -120(%rbp), %xmm0  # u_A
    movsd -224(%rbp), %xmm1  # c_A
    addsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm2  # u_B
    movsd -232(%rbp), %xmm3  # c_B
    addsd %xmm3, %xmm2
    maxsd %xmm2, %xmm0
    movsd %xmm0, -248(%rbp)  # S_R
    
    # Compute q* (intermediate velocity)
    movsd -168(%rbp), %xmm0  # rho_B
    movsd -176(%rbp), %xmm1  # u_B
    movsd -248(%rbp), %xmm2  # S_R
    subsd %xmm1, %xmm2       # S_R - u_B
    mulsd %xmm2, %xmm0       # rho_B * (S_R - u_B)
    mulsd -176(%rbp), %xmm0  # rho_B * u_B * (S_R - u_B)
    
    movsd -112(%rbp), %xmm2  # rho_A
    movsd -120(%rbp), %xmm3  # u_A
    movsd -240(%rbp), %xmm4  # S_L
    subsd %xmm3, %xmm4       # S_L - u_A
    mulsd %xmm4, %xmm2       # rho_A * (S_L - u_A)
    mulsd -120(%rbp), %xmm2  # rho_A * u_A * (S_L - u_A)
    
    subsd %xmm2, %xmm0
    movsd -144(%rbp), %xmm2  # p_A
    addsd %xmm2, %xmm0
    movsd -200(%rbp), %xmm2  # p_B
    subsd %xmm2, %xmm0       # numerator
    
    movsd -168(%rbp), %xmm2  # rho_B
    movsd -248(%rbp), %xmm3  # S_R
    movsd -176(%rbp), %xmm4  # u_B
    subsd %xmm4, %xmm3       # S_R - u_B
    mulsd %xmm3, %xmm2       # rho_B * (S_R - u_B)
    
    movsd -112(%rbp), %xmm3  # rho_A
    movsd -240(%rbp), %xmm4  # S_L
    movsd -120(%rbp), %xmm5  # u_A
    subsd %xmm5, %xmm4       # S_L - u_A
    mulsd %xmm4, %xmm3       # rho_A * (S_L - u_A)
    
    subsd %xmm3, %xmm2       # denominator
    divsd %xmm2, %xmm0       # q*
    movsd %xmm0, -256(%rbp)
    
    # Use FL flux (simplification)
    movsd -112(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -264(%rbp)  # mass flux
    
    movsd -112(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -144(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -272(%rbp)  # x-momentum flux
    
    movsd -112(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -280(%rbp)  # y-momentum flux
    
    movsd -112(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -288(%rbp)  # z-momentum flux
    
    # Energy total
    movsd -120(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1
    movsd -128(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1
    movsd -136(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    mulsd c_inv2(%rip), %xmm0
    movsd -112(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm1
    addsd %xmm1, %xmm0       # E_A
    movsd %xmm0, -296(%rbp)
    
    movsd -296(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -304(%rbp)  # energy flux
    
    # Add artificial viscosity
    movsd -104(%rbp), %xmm0  # cvisc
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .write_flux
    
    movsd -120(%rbp), %xmm0  # u_A
    movsd -176(%rbp), %xmm1  # u_B
    subsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd -104(%rbp), %xmm1  # cvisc
    mulsd %xmm1, %xmm0
    movsd %xmm0, -312(%rbp)  # nu
    
    movsd -264(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    movsd -168(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd -312(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -264(%rbp)
    
    movsd -272(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    movsd -120(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -168(%rbp), %xmm2
    movsd -176(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd -312(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -272(%rbp)
    
    movsd -280(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    movsd -128(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -168(%rbp), %xmm2
    movsd -184(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd -312(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -280(%rbp)
    
    movsd -288(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    movsd -136(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -168(%rbp), %xmm2
    movsd -192(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd -312(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -288(%rbp)
    
    movsd -304(%rbp), %xmm0
    movsd -296(%rbp), %xmm1
    movsd -216(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd -312(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -304(%rbp)
    
.write_flux:
    mov %r10, %rax
    imul $40, %rax
    movsd -264(%rbp), %xmm0
    movsd %xmm0, (%rbx, %rax)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, 8(%rbx, %rax)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, 16(%rbx, %rax)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, 24(%rbx, %rax)
    movsd -304(%rbp), %xmm0
    movsd %xmm0, 32(%rbx, %rax)
    
    inc %r10
    jmp .loop_faces
    
.write_zero:
    mov %r10, %rax
    imul $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx, %rax)
    movsd %xmm0, 8(%rbx, %rax)
    movsd %xmm0, 16(%rbx, %rax)
    movsd %xmm0, 24(%rbx, %rax)
    movsd %xmm0, 32(%rbx, %rax)
    
    inc %r10
    jmp .loop_faces
    
.done:
    add $1024, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
