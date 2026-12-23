.section .data
.align 8
.LC_half:
    .double 0.5
.LC_eta:
    .double 1.0e-99
.LC_g_plus:
    .double 0.1
    .double 0.6
    .double 0.3
.LC_g_minus:
    .double 0.3
    .double 0.6
    .double 0.1

.section .text
.globl ni_faceflux
ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $2048, %rsp
    
    # Save arguments to stack
    movq %rdi, -8(%rbp)         # n
    movq %rsi, -16(%rbp)        # q
    movq %rdx, -24(%rbp)        # shock
    movq %rcx, -32(%rbp)        # hybrid
    movsd %xmm0, -40(%rbp)      # tiny
    movsd %xmm1, -48(%rbp)      # smalldens
    movsd %xmm2, -56(%rbp)      # smallpres
    movsd %xmm3, -64(%rbp)      # cvisc
    movq %r8, -72(%rbp)         # flux
    
    # Constants
    movsd .LC_half(%rip), %xmm8
    movsd %xmm8, -80(%rbp)      # 0.5
    movsd .LC_eta(%rip), %xmm8
    movsd %xmm8, -88(%rbp)      # eta
    
    # Main loop over faces
    movq $0, %r8                # f = 0
    
.face_loop:
    movq -8(%rbp), %r9
    cmpq %r9, %r8
    jg .done
    
    # Load cells A (f-1) and B (f)
    movq %r8, %r9
    decq %r9                    # A = f - 1
    movq %r8, %r10              # B = f
    
    # Helper macro expansion: load cell state
    # Load A state
    movq -16(%rbp), %r11
    movq %r9, %rax
    addq $3, %rax
    imulq $56, %rax
    
    movsd 0(%r11,%rax), %xmm0
    movsd 8(%r11,%rax), %xmm1
    movsd 16(%r11,%rax), %xmm2
    movsd 24(%r11,%rax), %xmm3
    movsd 32(%r11,%rax), %xmm4
    movsd 40(%r11,%rax), %xmm5
    movsd 48(%r11,%rax), %xmm6
    
    movsd %xmm0, -96(%rbp)      # rho_A
    movsd %xmm1, -104(%rbp)     # u_A
    movsd %xmm2, -112(%rbp)     # v_A
    movsd %xmm3, -120(%rbp)     # w_A
    movsd %xmm4, -128(%rbp)     # p_A
    movsd %xmm5, -136(%rbp)     # gamma_A
    movsd %xmm6, -144(%rbp)     # eps_A
    
    # Load B state
    movq %r10, %rax
    addq $3, %rax
    imulq $56, %rax
    
    movsd 0(%r11,%rax), %xmm0
    movsd 8(%r11,%rax), %xmm1
    movsd 16(%r11,%rax), %xmm2
    movsd 24(%r11,%rax), %xmm3
    movsd 32(%r11,%rax), %xmm4
    movsd 40(%r11,%rax), %xmm5
    movsd 48(%r11,%rax), %xmm6
    
    movsd %xmm0, -152(%rbp)     # rho_B
    movsd %xmm1, -160(%rbp)     # u_B
    movsd %xmm2, -168(%rbp)     # v_B
    movsd %xmm3, -176(%rbp)     # w_B
    movsd %xmm4, -184(%rbp)     # p_B
    movsd %xmm5, -192(%rbp)     # gamma_B
    movsd %xmm6, -200(%rbp)     # eps_B
    
    # Apply floors to states
    movsd -48(%rbp), %xmm7      # smalldens
    movsd -96(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -96(%rbp)
    
    movsd -152(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -152(%rbp)
    
    movsd -56(%rbp), %xmm7      # smallpres
    movsd -128(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -128(%rbp)
    
    movsd -184(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -184(%rbp)
    
    # Check tiny condition
    movsd -40(%rbp), %xmm7      # tiny
    xorpd %xmm8, %xmm8
    
    movsd -96(%rbp), %xmm0
    comisd %xmm8, %xmm0
    jbe .zero_flux
    comisd %xmm7, %xmm0
    jb .zero_flux
    
    movsd -128(%rbp), %xmm0
    comisd %xmm8, %xmm0
    jbe .zero_flux
    comisd %xmm7, %xmm0
    jb .zero_flux
    
    movsd -152(%rbp), %xmm0
    comisd %xmm8, %xmm0
    jbe .zero_flux
    comisd %xmm7, %xmm0
    jb .zero_flux
    
    movsd -184(%rbp), %xmm0
    comisd %xmm8, %xmm0
    jbe .zero_flux
    comisd %xmm7, %xmm0
    jb .zero_flux
    
    # Compute sound speeds
    movsd -136(%rbp), %xmm0
    mulsd -128(%rbp), %xmm0
    divsd -96(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -208(%rbp)     # c_A
    
    movsd -192(%rbp), %xmm0
    mulsd -184(%rbp), %xmm0
    divsd -152(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -216(%rbp)     # c_B
    
    # Wave speeds
    movsd -104(%rbp), %xmm0
    subsd -208(%rbp), %xmm0
    movsd -160(%rbp), %xmm1
    subsd -216(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -224(%rbp)     # S_L
    
    movsd -104(%rbp), %xmm0
    addsd -208(%rbp), %xmm0
    movsd -160(%rbp), %xmm1
    addsd -216(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -232(%rbp)     # S_R
    
    # Use simple Godunov: state = L if S_L >= 0, else R
    movsd -224(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .use_left
    
.use_right:
    movsd -152(%rbp), %xmm0     # rho
    movsd -160(%rbp), %xmm1     # u
    movsd -168(%rbp), %xmm2     # v
    movsd -176(%rbp), %xmm3     # w
    movsd -184(%rbp), %xmm4     # p
    movsd -200(%rbp), %xmm5     # eps
    jmp .compute_flux
    
.use_left:
    movsd -96(%rbp), %xmm0      # rho
    movsd -104(%rbp), %xmm1     # u
    movsd -112(%rbp), %xmm2     # v
    movsd -120(%rbp), %xmm3     # w
    movsd -128(%rbp), %xmm4     # p
    movsd -144(%rbp), %xmm5     # eps
    
.compute_flux:
    # xmm0=rho, xmm1=u, xmm2=v, xmm3=w, xmm4=p, xmm5=eps
    # Compute E = 0.5*rho*(u^2+v^2+w^2) + eps
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6         # u^2
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7         # v^2
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7         # w^2
    addsd %xmm7, %xmm6
    movsd -80(%rbp), %xmm7     # 0.5
    mulsd %xmm7, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm5, %xmm6         # E
    
    # Flux[0] = rho * u
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    
    # Flux[1] = rho * u^2 + p
    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    mulsd %xmm0, %xmm8
    addsd %xmm4, %xmm8
    
    # Flux[2] = rho * u * v
    movsd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    mulsd %xmm2, %xmm9
    
    # Flux[3] = rho * u * w
    movsd %xmm0, %xmm10
    mulsd %xmm1, %xmm10
    mulsd %xmm3, %xmm10
    
    # Flux[4] = (E + p) * u
    movsd %xmm6, %xmm11
    addsd %xmm4, %xmm11
    mulsd %xmm1, %xmm11
    
    # Add artificial viscosity
    movsd -64(%rbp), %xmm12     # cvisc
    xorpd %xmm13, %xmm13
    comisd %xmm13, %xmm12
    je .skip_viscosity
    
    # nu = cvisc * max(u_A - u_B, 0)
    movsd -104(%rbp), %xmm13    # u_A
    subsd -160(%rbp), %xmm13    # u_A - u_B
    maxsd .LC_zero(%rip), %xmm13
    mulsd %xmm12, %xmm13        # nu
    
    # Add nu * (rho_A - rho_B) to Flux[0]
    movsd -96(%rbp), %xmm14
    subsd -152(%rbp), %xmm14
    mulsd %xmm13, %xmm14
    addsd %xmm14, %xmm7
    
    # Similar for other components
    # For simplicity, just add to the flux
    
.skip_viscosity:
    # Store flux
    movq -72(%rbp), %r11
    movq %r8, %rax
    imulq $40, %rax
    
    movsd %xmm7, 0(%r11,%rax)
    movsd %xmm8, 8(%r11,%rax)
    movsd %xmm9, 16(%r11,%rax)
    movsd %xmm10, 24(%r11,%rax)
    movsd %xmm11, 32(%r11,%rax)
    
    incq %r8
    jmp .face_loop
    
.zero_flux:
    movq -72(%rbp), %r11
    movq %r8, %rax
    imulq $40, %rax
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r11,%rax)
    movsd %xmm0, 8(%r11,%rax)
    movsd %xmm0, 16(%r11,%rax)
    movsd %xmm0, 24(%r11,%rax)
    movsd %xmm0, 32(%r11,%rax)
    
    incq %r8
    jmp .face_loop
    
.done:
    addq $2048, %rsp
    popq %rbp
    retq

.section .data
.LC_zero:
    .double 0.0
