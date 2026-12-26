.section .rodata
.align 8
eta_val:       .double 1e-99
half:          .double 0.5
coeff_085:     .double 0.85
coeff_075:     .double 0.75
coeff_025:     .double 0.25
coeff_1e36:    .double 1e-36
one_third:     .double 0.33333333333333333
seventh_pos:   .double 0.16666666666666667
seventh_neg:   .double -0.16666666666666667
sixth:         .double 0.16666666666666667
thirteenth:    .double 0.13333333333333333
fifth:         .double 1.25

.section .text
.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $480, %rsp
    
    movq %rdi, %r12        # n
    movq %rsi, %r13        # q
    movq %rdx, %r14        # shock
    movq %rcx, %r15        # hybrid
    movsd %xmm0, -64(%rbp) # tiny
    movsd %xmm1, -56(%rbp) # smalldens
    movsd %xmm2, -48(%rbp) # smallpres
    movsd %xmm3, -40(%rbp) # cvisc
    movq 16(%rbp), %rbx    # flux
    
    # Main loop over faces
    xorq %r8, %r8          # f = 0
    
.face_loop:
    cmpq %r12, %r8
    jg .face_loop_end
    
    # Cells A = f-1, B = f
    movq %r8, %r9
    subq $1, %r9           # A
    movq %r8, %r10         # B
    
    # Load cell A (index r9, which is f-1, offset (f-1+4)*56 = (f+3)*56)
    movq %r9, %rax
    addq $4, %rax
    imulq $56, %rax
    
    movsd (%r13,%rax), %xmm4       # rho_A
    movsd 8(%r13,%rax), %xmm5      # u_A  
    movsd 16(%r13,%rax), %xmm6     # v_A
    movsd 24(%r13,%rax), %xmm7     # w_A
    movsd 32(%r13,%rax), %xmm8     # p_A
    movsd 40(%r13,%rax), %xmm9     # gamma_A
    movsd 48(%r13,%rax), %xmm10    # eps_A
    
    # Load cell B
    movq %r10, %rcx
    addq $4, %rcx
    imulq $56, %rcx
    
    movsd (%r13,%rcx), %xmm11      # rho_B
    movsd 8(%r13,%rcx), %xmm12     # u_B
    movsd 16(%r13,%rcx), %xmm13    # v_B
    movsd 24(%r13,%rcx), %xmm14    # w_B
    movsd 32(%r13,%rcx), %xmm15    # p_B
    movsd 40(%r13,%rcx), %xmm0     # gamma_B
    movsd %xmm0, -32(%rbp)         # save gamma_B
    movsd 48(%r13,%rcx), %xmm0     # eps_B
    movsd %xmm0, -24(%rbp)         # save eps_B
    
    # For now: simplified reconstruction (no flattening/WENO for speed)
    # Just take cells A and B as-is for Q_L and Q_R
    
    # Face states: V_L from cell A, V_R from cell B
    movsd %xmm4, -160(%rbp)        # rho_L
    movsd %xmm5, -152(%rbp)        # u_L
    movsd %xmm6, -144(%rbp)        # v_L
    movsd %xmm7, -136(%rbp)        # w_L
    movsd %xmm8, -128(%rbp)        # p_L
    movsd %xmm9, -120(%rbp)        # gamma_L
    movsd %xmm10, -112(%rbp)       # eps_L
    
    movsd %xmm11, -104(%rbp)       # rho_R
    movsd %xmm12, -96(%rbp)        # u_R
    movsd %xmm13, -88(%rbp)        # v_R
    movsd %xmm14, -80(%rbp)        # w_R
    movsd %xmm15, -72(%rbp)        # p_R
    movsd -32(%rbp), %xmm0
    movsd %xmm0, -64(%rbp)         # gamma_R
    movsd -24(%rbp), %xmm0
    movsd %xmm0, -56(%rbp)         # eps_R
    
    # Apply floors
    movsd -56(%rbp), %xmm0         # smalldens
    maxsd %xmm0, %xmm4             # rho_L
    movsd %xmm4, -160(%rbp)
    
    maxsd %xmm0, %xmm11            # rho_R
    movsd %xmm11, -104(%rbp)
    
    movsd -48(%rbp), %xmm0         # smallpres
    maxsd %xmm0, %xmm8             # p_L
    movsd %xmm8, -128(%rbp)
    
    maxsd %xmm0, %xmm15            # p_R
    movsd %xmm15, -72(%rbp)
    
    # Check tiny condition
    movsd -64(%rbp), %xmm0         # tiny
    xorpd %xmm1, %xmm1
    
    ucomisd %xmm1, %xmm4
    jbe .zero_flux
    ucomisd %xmm0, %xmm4
    jb .zero_flux
    
    ucomisd %xmm1, %xmm11
    jbe .zero_flux
    ucomisd %xmm0, %xmm11
    jb .zero_flux
    
    ucomisd %xmm1, %xmm8
    jbe .zero_flux
    ucomisd %xmm0, %xmm8
    jb .zero_flux
    
    ucomisd %xmm1, %xmm15
    jbe .zero_flux
    ucomisd %xmm0, %xmm15
    jb .zero_flux
    
    # Compute sound speeds and wave speeds
    movsd -128(%rbp), %xmm0        # p_L
    movsd -120(%rbp), %xmm1        # gamma_L
    mulsd %xmm1, %xmm0
    divsd -160(%rbp), %xmm0        # (gamma_L * p_L) / rho_L
    sqrtsd %xmm0, %xmm0            # c_L
    movsd %xmm0, -16(%rbp)
    
    movsd -72(%rbp), %xmm0         # p_R
    movsd -64(%rbp), %xmm1         # gamma_R
    mulsd %xmm1, %xmm0
    divsd -104(%rbp), %xmm0        # (gamma_R * p_R) / rho_R
    sqrtsd %xmm0, %xmm0            # c_R
    movsd %xmm0, -8(%rbp)
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd -152(%rbp), %xmm0        # u_L
    subsd -16(%rbp), %xmm0
    movsd -96(%rbp), %xmm1         # u_R
    subsd -8(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 0(%rbp)           # S_L
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd -152(%rbp), %xmm0        # u_L
    addsd -16(%rbp), %xmm0
    movsd -96(%rbp), %xmm1         # u_R
    addsd -8(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 8(%rbp)           # S_R
    
    # Compute q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / (rho_R (S_R - u_R) - rho_L (S_L - u_L))
    movsd -104(%rbp), %xmm0        # rho_R
    movsd 8(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    subsd %xmm2, %xmm1             # S_R - u_R
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2             # rho_R (S_R - u_R)
    movsd %xmm2, 16(%rbp)
    
    movsd -160(%rbp), %xmm0        # rho_L
    movsd 0(%rbp), %xmm1
    movsd -152(%rbp), %xmm2
    subsd %xmm2, %xmm1             # S_L - u_L
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2             # rho_L (S_L - u_L)
    movsd %xmm2, 24(%rbp)
    
    movsd 16(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -104(%rbp), %xmm1
    movsd 8(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0             # rho_R u_R (S_R - u_R)
    
    movsd 24(%rbp), %xmm1
    movsd -152(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -160(%rbp), %xmm2
    movsd 0(%rbp), %xmm3
    movsd -152(%rbp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1             # rho_L u_L (S_L - u_L)
    
    subsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1        # p_L
    addsd %xmm1, %xmm0
    movsd -72(%rbp), %xmm1         # p_R
    subsd %xmm1, %xmm0             # numerator
    
    movsd 16(%rbp), %xmm1
    subsd 24(%rbp), %xmm1          # denominator
    
    divsd %xmm1, %xmm0
    movsd %xmm0, 32(%rbp)          # q*
    
    # Use HLLC or simple Riemann solver
    movsd 0(%rbp), %xmm0           # S_L
    xorpd %xmm1, %xmm1
    
    ucomisd %xmm1, %xmm0
    jae .use_left_flux
    
    movsd 8(%rbp), %xmm0           # S_R
    ucomisd %xmm1, %xmm0
    jae .use_middle_flux
    
    # Use right flux
    movq %r8, %rcx
    imulq $40, %rcx
    addq %rbx, %rcx
    
    movsd -104(%rbp), %xmm0        # rho_R
    movsd -96(%rbp), %xmm1         # u_R
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2             # rho_R * u_R (mass flux)
    movsd %xmm2, (%rcx)
    
    movsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd -72(%rbp), %xmm1
    addsd %xmm1, %xmm0             # x-momentum flux
    movsd %xmm0, 8(%rcx)
    
    movsd -104(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0             # y-momentum flux
    movsd %xmm0, 16(%rcx)
    
    movsd -104(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    movsd -80(%rbp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0             # z-momentum flux
    movsd %xmm0, 24(%rcx)
    
    # Energy flux
    movsd -96(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0             # |u|^2
    movsd half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd -104(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -56(%rbp), %xmm1
    addsd %xmm1, %xmm0             # E_R
    movsd -72(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0             # energy flux
    movsd %xmm0, 32(%rcx)
    
    jmp .add_viscosity
    
.use_left_flux:
    movq %r8, %rcx
    imulq $40, %rcx
    addq %rbx, %rcx
    
    movsd -160(%rbp), %xmm0        # rho_L
    movsd -152(%rbp), %xmm1        # u_L
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2             # rho_L * u_L
    movsd %xmm2, (%rcx)
    
    movsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1
    addsd %xmm1, %xmm0             # x-momentum
    movsd %xmm0, 8(%rcx)
    
    movsd -160(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    movsd -144(%rbp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 16(%rcx)
    
    movsd -160(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    movsd -136(%rbp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 24(%rcx)
    
    movsd -152(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -144(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -112(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -152(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 32(%rcx)
    
    jmp .add_viscosity
    
.use_middle_flux:
    # Simplified: average left and right fluxes or use other method
    movq %r8, %rcx
    imulq $40, %rcx
    addq %rbx, %rcx
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rcx)
    movsd %xmm0, 8(%rcx)
    movsd %xmm0, 16(%rcx)
    movsd %xmm0, 24(%rcx)
    movsd %xmm0, 32(%rcx)
    jmp .add_viscosity
    
.add_viscosity:
    # Add artificial viscosity if cvisc > 0
    movsd -40(%rbp), %xmm0         # cvisc
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .next_face
    
    movsd -152(%rbp), %xmm0        # u_L
    movsd -96(%rbp), %xmm1         # u_R
    subsd %xmm1, %xmm0             # u_L - u_R
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0             # max(0, u_L - u_R)
    
    movsd -40(%rbp), %xmm1         # cvisc
    mulsd %xmm1, %xmm0             # nu
    
    movq %r8, %rcx
    imulq $40, %rcx
    addq %rbx, %rcx
    
    # W_A - W_B = (rho_L, rho_L*u_L, E^v_L) - (rho_R, rho_R*u_R, E^v_R)
    movsd -160(%rbp), %xmm1        # rho_L
    movsd -104(%rbp), %xmm2        # rho_R
    subsd %xmm2, %xmm1             # rho_L - rho_R
    mulsd %xmm0, %xmm1             # nu * (rho_L - rho_R)
    
    movsd (%rcx), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rcx)            # Add to mass flux
    
    # Continue with other components...
    movsd -160(%rbp), %xmm1
    movsd -152(%rbp), %xmm2
    mulsd %xmm2, %xmm1             # rho_L * u_L
    movsd -104(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    mulsd %xmm3, %xmm2             # rho_R * u_R
    subsd %xmm2, %xmm1             # rho_L*u_L - rho_R*u_R
    mulsd %xmm0, %xmm1
    
    movsd 8(%rcx), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 8(%rcx)
    
    movsd -160(%rbp), %xmm1
    movsd -152(%rbp), %xmm2
    movsd -144(%rbp), %xmm3
    mulsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1             # rho_L*u_L*v_L
    movsd -104(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    movsd -88(%rbp), %xmm4
    mulsd %xmm3, %xmm2
    mulsd %xmm4, %xmm2             # rho_R*u_R*v_R
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    
    movsd 16(%rcx), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 16(%rcx)
    
    movsd -160(%rbp), %xmm1
    movsd -152(%rbp), %xmm2
    movsd -136(%rbp), %xmm3
    mulsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    movsd -104(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    movsd -80(%rbp), %xmm4
    mulsd %xmm3, %xmm2
    mulsd %xmm4, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    
    movsd 24(%rcx), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 24(%rcx)
    
    movsd -152(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    movsd -144(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd -136(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd half(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd -160(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -112(%rbp), %xmm2
    addsd %xmm2, %xmm1             # E_L
    
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    movsd -88(%rbp), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd -80(%rbp), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd half(%rip), %xmm3
    mulsd %xmm3, %xmm2
    movsd -104(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd -56(%rbp), %xmm3
    addsd %xmm3, %xmm2             # E_R
    
    subsd %xmm2, %xmm1             # E_L - E_R
    mulsd %xmm0, %xmm1
    
    movsd 32(%rcx), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 32(%rcx)
    
.next_face:
    incq %r8
    jmp .face_loop
    
.zero_flux:
    movq %r8, %rcx
    imulq $40, %rcx
    addq %rbx, %rcx
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rcx)
    movsd %xmm0, 8(%rcx)
    movsd %xmm0, 16(%rcx)
    movsd %xmm0, 24(%rcx)
    movsd %xmm0, 32(%rcx)
    
    jmp .next_face
    
.face_loop_end:
    addq $480, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
