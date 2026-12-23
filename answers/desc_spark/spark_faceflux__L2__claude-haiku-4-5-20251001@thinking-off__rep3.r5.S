.data
.align 8
eta_const:      .double 1e-99
c_1e36:         .double 1e-36
c_0_1:          .double 0.1
c_0_3:          .double 0.3
c_0_5:          .double 0.5
c_0_6:          .double 0.6
c_1_0:          .double 1.0
c_2_0:          .double 2.0
c_1_3:          .double 0.33333333333333331
c_5_6:          .double 0.83333333333333337
c_1_6:          .double 0.16666666666666666
c_7_6:          .double 1.1666666666666667
c_11_6:         .double 1.8333333333333333
c_13_12:        .double 1.0833333333333333
c_1_4:          .double 0.25
c_1_12:         .double 0.083333333333333329
c_0_75:         .double 0.75
c_0_85:         .double 0.85
c_0_25:         .double 0.25
c_zero:         .double 0.0

.text
.globl spark_faceflux

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    
    # Allocate stack space first (must be before pushing other regs)
    sub $2048, %rsp
    
    # Now push callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save parameters
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %rcx, %r10           # r10 = hybrid
    mov %r8, %r15            # r15 = flux
    
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    xor %r11, %r11           # f = 0
    
.face_loop:
    cmp %r12, %r11
    jg .done
    
    # Face f between cells A = f-1 and B = f
    mov %r11, %r9
    
    # Load cell A (f-1)
    mov %r9, %rax
    sub $1, %rax             # A index
    add $4, %rax             # Offset by 4
    imul $56, %rax           # (index+4) * 56 = (index+4) * 7 * 8
    
    movsd (%r13,%rax,1), %xmm4       # rho_A
    movsd 8(%r13,%rax,1), %xmm5      # u_A
    movsd 16(%r13,%rax,1), %xmm6     # v_A
    movsd 24(%r13,%rax,1), %xmm7     # w_A
    movsd 32(%r13,%rax,1), %xmm8     # p_A
    movsd 40(%r13,%rax,1), %xmm9     # gamma_A
    movsd 48(%r13,%rax,1), %xmm10    # eps_A
    
    movsd %xmm4, -40(%rbp)
    movsd %xmm5, -48(%rbp)
    movsd %xmm6, -56(%rbp)
    movsd %xmm7, -64(%rbp)
    movsd %xmm8, -72(%rbp)
    movsd %xmm9, -80(%rbp)
    movsd %xmm10, -88(%rbp)
    
    # Load cell B (f)
    mov %r9, %rax
    add $4, %rax
    imul $56, %rax
    
    movsd (%r13,%rax,1), %xmm4       # rho_B
    movsd 8(%r13,%rax,1), %xmm5      # u_B
    movsd 16(%r13,%rax,1), %xmm6     # v_B
    movsd 24(%r13,%rax,1), %xmm7     # w_B
    movsd 32(%r13,%rax,1), %xmm8     # p_B
    movsd 40(%r13,%rax,1), %xmm9     # gamma_B
    movsd 48(%r13,%rax,1), %xmm10    # eps_B
    
    movsd %xmm4, -96(%rbp)
    movsd %xmm5, -104(%rbp)
    movsd %xmm6, -112(%rbp)
    movsd %xmm7, -120(%rbp)
    movsd %xmm8, -128(%rbp)
    movsd %xmm9, -136(%rbp)
    movsd %xmm10, -144(%rbp)
    
    # For now, use unreconstructed values as face states
    movsd -40(%rbp), %xmm4   # rho_L
    movsd -48(%rbp), %xmm5   # u_L
    movsd -56(%rbp), %xmm6   # v_L
    movsd -64(%rbp), %xmm7   # w_L
    movsd -72(%rbp), %xmm8   # p_L
    movsd -80(%rbp), %xmm9   # gamma_L
    movsd -88(%rbp), %xmm10  # eps_L
    
    movsd -96(%rbp), %xmm11  # rho_R
    movsd -104(%rbp), %xmm12 # u_R
    movsd -112(%rbp), %xmm13 # v_R
    movsd -120(%rbp), %xmm14 # w_R
    movsd -128(%rbp), %xmm0  # p_R
    movsd -136(%rbp), %xmm1  # gamma_R
    movsd -144(%rbp), %xmm2  # eps_R
    
    # Apply minimum values
    movsd -16(%rbp), %xmm3
    maxsd %xmm3, %xmm4
    maxsd %xmm3, %xmm11
    
    movsd -24(%rbp), %xmm3
    maxsd %xmm3, %xmm8
    maxsd %xmm3, %xmm0
    
    movsd %xmm4, -152(%rbp)
    movsd %xmm5, -160(%rbp)
    movsd %xmm6, -168(%rbp)
    movsd %xmm7, -176(%rbp)
    movsd %xmm8, -184(%rbp)
    movsd %xmm9, -192(%rbp)
    movsd %xmm10, -200(%rbp)
    
    movsd %xmm11, -208(%rbp)
    movsd %xmm12, -216(%rbp)
    movsd %xmm13, -224(%rbp)
    movsd %xmm14, -232(%rbp)
    movsd %xmm0, -240(%rbp)
    movsd %xmm1, -248(%rbp)
    movsd %xmm2, -256(%rbp)
    
    # Check for tiny values
    movsd -8(%rbp), %xmm3
    
    movsd -152(%rbp), %xmm4
    movsd -208(%rbp), %xmm11
    movsd -184(%rbp), %xmm8
    movsd -240(%rbp), %xmm0
    
    xorpd %xmm15, %xmm15
    comisd %xmm3, %xmm4
    jbe .zero_flux_face
    comisd %xmm3, %xmm11
    jbe .zero_flux_face
    comisd %xmm3, %xmm8
    jbe .zero_flux_face
    comisd %xmm3, %xmm0
    jbe .zero_flux_face
    
    # Compute sound speeds
    movsd -192(%rbp), %xmm3
    mulsd -184(%rbp), %xmm3
    divsd %xmm4, %xmm3
    sqrtsd %xmm3, %xmm3
    movsd %xmm3, -264(%rbp)
    
    movsd -248(%rbp), %xmm2
    mulsd -240(%rbp), %xmm2
    divsd %xmm11, %xmm2
    sqrtsd %xmm2, %xmm2
    movsd %xmm2, -272(%rbp)
    
    # Compute S_L and S_R
    movsd -160(%rbp), %xmm5
    movsd -264(%rbp), %xmm3
    movsd %xmm5, %xmm2
    subsd %xmm3, %xmm2
    
    movsd -216(%rbp), %xmm12
    movsd -272(%rbp), %xmm3
    movsd %xmm12, %xmm1
    subsd %xmm3, %xmm1
    
    minsd %xmm1, %xmm2
    movsd %xmm2, -280(%rbp)
    
    movsd %xmm5, %xmm2
    movsd -264(%rbp), %xmm3
    addsd %xmm3, %xmm2
    
    movsd %xmm12, %xmm1
    movsd -272(%rbp), %xmm3
    addsd %xmm3, %xmm1
    
    maxsd %xmm1, %xmm2
    movsd %xmm2, -288(%rbp)
    
    # Compute q*
    movsd -280(%rbp), %xmm2
    movsd -288(%rbp), %xmm3
    
    movsd %xmm4, %xmm1
    movsd %xmm2, %xmm14
    subsd %xmm5, %xmm14
    mulsd %xmm14, %xmm1
    movsd %xmm1, -296(%rbp)
    
    movsd %xmm11, %xmm1
    movsd %xmm3, %xmm14
    subsd %xmm12, %xmm14
    mulsd %xmm14, %xmm1
    
    movsd -296(%rbp), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, -304(%rbp)
    
    # numerator for q*
    movsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1
    movsd -280(%rbp), %xmm14
    movsd %xmm14, %xmm2
    subsd %xmm5, %xmm2
    mulsd %xmm2, %xmm1
    
    movsd %xmm11, %xmm2
    mulsd %xmm12, %xmm2
    movsd -288(%rbp), %xmm14
    movsd %xmm14, %xmm3
    subsd %xmm12, %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1
    
    movsd -184(%rbp), %xmm2
    movsd -240(%rbp), %xmm3
    subsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    movsd -304(%rbp), %xmm2
    divsd %xmm2, %xmm1
    movsd %xmm1, -312(%rbp)
    
    # Determine flux based on wave structure
    movsd -280(%rbp), %xmm2
    xorpd %xmm14, %xmm14
    comisd %xmm14, %xmm2
    jge .flux_from_left
    
    movsd -312(%rbp), %xmm2
    comisd %xmm14, %xmm2
    jl .check_sr
    
    jmp .compute_flux_left_star
    
.flux_from_left:
    jmp .compute_flux_left
    
.check_sr:
    movsd -288(%rbp), %xmm2
    comisd %xmm14, %xmm2
    jl .flux_from_right
    
    jmp .compute_flux_right_star
    
.flux_from_right:
    jmp .compute_flux_right
    
.compute_flux_left:
    movsd -152(%rbp), %xmm4
    movsd -160(%rbp), %xmm5
    
    movsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, -320(%rbp)
    
    movsd %xmm1, %xmm2
    mulsd %xmm5, %xmm2
    movsd -184(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -328(%rbp)
    
    movsd %xmm1, %xmm2
    movsd -168(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -336(%rbp)
    
    movsd %xmm1, %xmm2
    movsd -176(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -344(%rbp)
    
    movsd %xmm4, %xmm2
    movsd %xmm5, %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm5, %xmm2
    movsd c_0_5(%rip), %xmm3
    mulsd %xmm3, %xmm2
    movsd -200(%rbp), %xmm3
    addsd %xmm3, %xmm2
    
    movsd %xmm2, %xmm3
    movsd -184(%rbp), %xmm1
    addsd %xmm1, %xmm3
    movsd %xmm5, %xmm1
    mulsd %xmm1, %xmm3
    movsd %xmm3, -352(%rbp)
    
    jmp .apply_viscosity
    
.compute_flux_left_star:
    movsd -152(%rbp), %xmm4
    movsd -160(%rbp), %xmm5
    
    movsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, -320(%rbp)
    
    movsd %xmm1, %xmm2
    mulsd %xmm5, %xmm2
    movsd -184(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -328(%rbp)
    
    movsd %xmm1, %xmm2
    movsd -168(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -336(%rbp)
    
    movsd %xmm1, %xmm2
    movsd -176(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -344(%rbp)
    
    movsd %xmm4, %xmm2
    movsd %xmm5, %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm5, %xmm2
    movsd c_0_5(%rip), %xmm3
    mulsd %xmm3, %xmm2
    movsd -200(%rbp), %xmm3
    addsd %xmm3, %xmm2
    
    movsd %xmm2, %xmm3
    movsd -184(%rbp), %xmm1
    addsd %xmm1, %xmm3
    movsd %xmm5, %xmm1
    mulsd %xmm1, %xmm3
    movsd %xmm3, -352(%rbp)
    
    jmp .apply_viscosity
    
.compute_flux_right:
    movsd -208(%rbp), %xmm4
    movsd -216(%rbp), %xmm5
    
    movsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, -320(%rbp)
    
    movsd %xmm1, %xmm2
    mulsd %xmm5, %xmm2
    movsd -240(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -328(%rbp)
    
    movsd %xmm1, %xmm2
    movsd -224(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -336(%rbp)
    
    movsd %xmm1, %xmm2
    movsd -232(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -344(%rbp)
    
    movsd %xmm4, %xmm2
    movsd %xmm5, %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm5, %xmm2
    movsd c_0_5(%rip), %xmm3
    mulsd %xmm3, %xmm2
    movsd -256(%rbp), %xmm3
    addsd %xmm3, %xmm2
    
    movsd %xmm2, %xmm3
    movsd -240(%rbp), %xmm1
    addsd %xmm1, %xmm3
    movsd %xmm5, %xmm1
    mulsd %xmm1, %xmm3
    movsd %xmm3, -352(%rbp)
    
    jmp .apply_viscosity
    
.compute_flux_right_star:
    movsd -208(%rbp), %xmm4
    movsd -216(%rbp), %xmm5
    
    movsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, -320(%rbp)
    
    movsd %xmm1, %xmm2
    mulsd %xmm5, %xmm2
    movsd -240(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -328(%rbp)
    
    movsd %xmm1, %xmm2
    movsd -224(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -336(%rbp)
    
    movsd %xmm1, %xmm2
    movsd -232(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -344(%rbp)
    
    movsd %xmm4, %xmm2
    movsd %xmm5, %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm5, %xmm2
    movsd c_0_5(%rip), %xmm3
    mulsd %xmm3, %xmm2
    movsd -256(%rbp), %xmm3
    addsd %xmm3, %xmm2
    
    movsd %xmm2, %xmm3
    movsd -240(%rbp), %xmm1
    addsd %xmm1, %xmm3
    movsd %xmm5, %xmm1
    mulsd %xmm1, %xmm3
    movsd %xmm3, -352(%rbp)
    
    jmp .apply_viscosity
    
.zero_flux_face:
    xorpd %xmm0, %xmm0
    movsd %xmm0, -320(%rbp)
    movsd %xmm0, -328(%rbp)
    movsd %xmm0, -336(%rbp)
    movsd %xmm0, -344(%rbp)
    movsd %xmm0, -352(%rbp)
    
.apply_viscosity:
    movsd -32(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .store_flux_face
    
    movsd -48(%rbp), %xmm1
    movsd -104(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd c_zero(%rip), %xmm2
    maxsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    
    movsd -40(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd -320(%rbp), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, -320(%rbp)
    
    movsd -40(%rbp), %xmm2
    movsd -48(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd -96(%rbp), %xmm3
    movsd -104(%rbp), %xmm0
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd -328(%rbp), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, -328(%rbp)
    
    movsd -40(%rbp), %xmm2
    movsd -56(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd -96(%rbp), %xmm3
    movsd -112(%rbp), %xmm0
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd -336(%rbp), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, -336(%rbp)
    
    movsd -40(%rbp), %xmm2
    movsd -64(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd -96(%rbp), %xmm3
    movsd -120(%rbp), %xmm0
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd -344(%rbp), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, -344(%rbp)
    
    movsd -40(%rbp), %xmm2
    movsd -48(%rbp), %xmm3
    movsd %xmm3, %xmm0
    mulsd %xmm0, %xmm2
    mulsd %xmm3, %xmm2
    movsd c_0_5(%rip), %xmm0
    mulsd %xmm0, %xmm2
    movsd -88(%rbp), %xmm0
    addsd %xmm0, %xmm2
    
    movsd -96(%rbp), %xmm3
    movsd -104(%rbp), %xmm0
    movsd %xmm0, %xmm4
    mulsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    movsd c_0_5(%rip), %xmm4
    mulsd %xmm4, %xmm3
    movsd -144(%rbp), %xmm4
    addsd %xmm4, %xmm3
    
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd -352(%rbp), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, -352(%rbp)
    
.store_flux_face:
    mov %r11, %rax
    imul $40, %rax
    
    movsd -320(%rbp), %xmm0
    movsd %xmm0, (%r15,%rax,1)
    
    movsd -328(%rbp), %xmm0
    movsd %xmm0, 8(%r15,%rax,1)
    
    movsd -336(%rbp), %xmm0
    movsd %xmm0, 16(%r15,%rax,1)
    
    movsd -344(%rbp), %xmm0
    movsd %xmm0, 24(%r15,%rax,1)
    
    movsd -352(%rbp), %xmm0
    movsd %xmm0, 32(%r15,%rax,1)
    
    inc %r11
    jmp .face_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    add $2048, %rsp
    pop %rbp
    ret
