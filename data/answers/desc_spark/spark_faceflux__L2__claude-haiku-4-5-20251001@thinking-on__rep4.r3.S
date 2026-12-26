.section .rodata
.align 8
eta_val:       .double 1e-99
half:          .double 0.5
one_third:     .double 0.33333333333333333
coeff_085:     .double 0.85
coeff_075:     .double 0.75
coeff_025:     .double 0.25
coeff_tau5:    .double 1e-36
coeff_13_12:   .double 1.0833333333333333
coeff_1_4:     .double 0.25

.section .text
.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $2048, %rsp
    
    # Save all arguments and parameters in local area (negative offsets only)
    movq %rdi, -8(%rbp)            # n
    movq %rsi, -16(%rbp)           # q (pointer)
    movq %rdx, -24(%rbp)           # shock (pointer)
    movq %rcx, -32(%rbp)           # hybrid
    movsd %xmm0, -40(%rbp)         # tiny
    movsd %xmm1, -48(%rbp)         # smalldens
    movsd %xmm2, -56(%rbp)         # smallpres
    movsd %xmm3, -64(%rbp)         # cvisc
    
    # Get flux pointer from 7th argument on stack
    movq 16(%rbp), %rax
    movq %rax, -72(%rbp)           # flux (local copy)
    
    xorq %r8, %r8                  # f = 0
    
.face_loop:
    movq -8(%rbp), %r12
    cmpq %r12, %r8
    jg .face_loop_end
    
    # Cells A = f-1, B = f
    movq %r8, %r9
    subq $1, %r9                   # A = f-1
    movq %r8, %r10                 # B = f
    
    movq -16(%rbp), %r13           # q pointer
    movq -72(%rbp), %rbx           # flux pointer
    
    # Load cell A at index f-1
    movq %r9, %rax
    addq $4, %rax
    imulq $56, %rax                # offset = 56 * (cell_index + 4)
    
    movsd 0(%r13,%rax), %xmm0      # rho_A
    movsd 8(%r13,%rax), %xmm1      # u_A
    movsd 16(%r13,%rax), %xmm2     # v_A
    movsd 24(%r13,%rax), %xmm3     # w_A
    movsd 32(%r13,%rax), %xmm4     # p_A
    movsd 40(%r13,%rax), %xmm5     # gamma_A
    movsd 48(%r13,%rax), %xmm6     # eps_A
    
    # Save cell A values (local storage at -200 to -100)
    movsd %xmm0, -80(%rbp)         # rho_A
    movsd %xmm1, -88(%rbp)         # u_A
    movsd %xmm2, -96(%rbp)         # v_A
    movsd %xmm3, -104(%rbp)        # w_A
    movsd %xmm4, -112(%rbp)        # p_A
    movsd %xmm5, -120(%rbp)        # gamma_A
    movsd %xmm6, -128(%rbp)        # eps_A
    
    # Load cell B at index f
    movq %r10, %rcx
    addq $4, %rcx
    imulq $56, %rcx
    
    movsd 0(%r13,%rcx), %xmm0      # rho_B
    movsd 8(%r13,%rcx), %xmm1      # u_B
    movsd 16(%r13,%rcx), %xmm2     # v_B
    movsd 24(%r13,%rcx), %xmm3     # w_B
    movsd 32(%r13,%rcx), %xmm4     # p_B
    movsd 40(%r13,%rcx), %xmm5     # gamma_B
    movsd 48(%r13,%rcx), %xmm6     # eps_B
    
    # Save cell B values
    movsd %xmm0, -136(%rbp)        # rho_B
    movsd %xmm1, -144(%rbp)        # u_B
    movsd %xmm2, -152(%rbp)        # v_B
    movsd %xmm3, -160(%rbp)        # w_B
    movsd %xmm4, -168(%rbp)        # p_B
    movsd %xmm5, -176(%rbp)        # gamma_B
    movsd %xmm6, -184(%rbp)        # eps_B
    
    # Check for tiny density/pressure
    movsd -40(%rbp), %xmm7         # tiny
    xorpd %xmm8, %xmm8
    
    # If any density or pressure is tiny, output zero flux
    movsd -80(%rbp), %xmm0
    comisd %xmm8, %xmm0
    jbe .store_zero_flux
    comisd %xmm7, %xmm0
    jb .store_zero_flux
    
    movsd -136(%rbp), %xmm0
    comisd %xmm8, %xmm0
    jbe .store_zero_flux
    comisd %xmm7, %xmm0
    jb .store_zero_flux
    
    movsd -112(%rbp), %xmm0
    comisd %xmm8, %xmm0
    jbe .store_zero_flux
    comisd %xmm7, %xmm0
    jb .store_zero_flux
    
    movsd -168(%rbp), %xmm0
    comisd %xmm8, %xmm0
    jbe .store_zero_flux
    comisd %xmm7, %xmm0
    jb .store_zero_flux
    
    # Apply minimum density and pressure floors
    movsd -48(%rbp), %xmm9         # smalldens
    movsd -80(%rbp), %xmm0
    maxsd %xmm9, %xmm0
    movsd %xmm0, -80(%rbp)
    
    movsd -136(%rbp), %xmm0
    maxsd %xmm9, %xmm0
    movsd %xmm0, -136(%rbp)
    
    movsd -56(%rbp), %xmm9         # smallpres
    movsd -112(%rbp), %xmm0
    maxsd %xmm9, %xmm0
    movsd %xmm0, -112(%rbp)
    
    movsd -168(%rbp), %xmm0
    maxsd %xmm9, %xmm0
    movsd %xmm0, -168(%rbp)
    
    # Simplified HLLC Riemann solver
    # Compute sound speeds: c = sqrt(gamma * p / rho)
    movsd -112(%rbp), %xmm0        # p_A
    movsd -120(%rbp), %xmm1        # gamma_A
    mulsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -192(%rbp)        # c_A
    
    movsd -168(%rbp), %xmm0        # p_B
    movsd -176(%rbp), %xmm1        # gamma_B
    mulsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -200(%rbp)        # c_B
    
    # S_L = min(u_A - c_A, u_B - c_B)
    movsd -88(%rbp), %xmm0         # u_A
    subsd -192(%rbp), %xmm0
    movsd -144(%rbp), %xmm1        # u_B
    subsd -200(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -208(%rbp)        # S_L
    
    # S_R = max(u_A + c_A, u_B + c_B)
    movsd -88(%rbp), %xmm0
    addsd -192(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    addsd -200(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -216(%rbp)        # S_R
    
    # Choose flux based on wave speeds
    xorpd %xmm7, %xmm7
    movsd -208(%rbp), %xmm0        # S_L
    comisd %xmm7, %xmm0
    jae .use_left
    
    movsd -216(%rbp), %xmm0        # S_R
    comisd %xmm7, %xmm0
    jb .use_right
    
    # Use HLLC middle state (or just average for simplicity)
    movq %r8, %rcx
    imulq $40, %rcx
    addq %rbx, %rcx
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rcx)           # Zero flux for now
    movsd %xmm0, 8(%rcx)
    movsd %xmm0, 16(%rcx)
    movsd %xmm0, 24(%rcx)
    movsd %xmm0, 32(%rcx)
    
    jmp .add_visc
    
.use_left:
    movq %r8, %rcx
    imulq $40, %rcx
    addq %rbx, %rcx
    
    # Flux from left state
    movsd -80(%rbp), %xmm0         # rho_A
    movsd -88(%rbp), %xmm1         # u_A
    mulsd %xmm1, %xmm0             # rho_A * u_A
    movsd %xmm0, 0(%rcx)
    
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd -112(%rbp), %xmm1
    addsd %xmm1, %xmm2
    movsd %xmm2, 8(%rcx)
    
    movsd -80(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 16(%rcx)
    
    movsd -80(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    movsd -104(%rbp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 24(%rcx)
    
    movsd -88(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -104(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -112(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 32(%rcx)
    
    jmp .add_visc
    
.use_right:
    movq %r8, %rcx
    imulq $40, %rcx
    addq %rbx, %rcx
    
    # Flux from right state
    movsd -136(%rbp), %xmm0        # rho_B
    movsd -144(%rbp), %xmm1        # u_B
    mulsd %xmm1, %xmm0
    movsd %xmm0, 0(%rcx)
    
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd -168(%rbp), %xmm1
    addsd %xmm1, %xmm2
    movsd %xmm2, 8(%rcx)
    
    movsd -136(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    movsd -152(%rbp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 16(%rcx)
    
    movsd -136(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    movsd -160(%rbp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 24(%rcx)
    
    movsd -144(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -152(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -168(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -144(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 32(%rcx)
    
    jmp .add_visc
    
.add_visc:
    # Add artificial viscosity if cvisc > 0
    movsd -64(%rbp), %xmm0         # cvisc
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .next_face
    
    movsd -88(%rbp), %xmm1         # u_A
    movsd -144(%rbp), %xmm2        # u_B
    subsd %xmm2, %xmm1
    maxsd %xmm1, %xmm1
    
    movq %r8, %rcx
    imulq $40, %rcx
    addq %rbx, %rcx
    
    mulsd %xmm0, %xmm1             # nu = cvisc * max(u_A - u_B, 0)
    
    # Add viscosity term: nu * (W_A - W_B)
    movsd -80(%rbp), %xmm0
    movsd -136(%rbp), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    addsd 0(%rcx), %xmm0
    movsd %xmm0, 0(%rcx)
    
    movsd -80(%rbp), %xmm0
    movsd -88(%rbp), %xmm2
    mulsd %xmm2, %xmm0
    movsd -136(%rbp), %xmm2
    movsd -144(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    addsd 8(%rcx), %xmm0
    movsd %xmm0, 8(%rcx)
    
    movsd -80(%rbp), %xmm0
    movsd -88(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    mulsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd -136(%rbp), %xmm2
    movsd -144(%rbp), %xmm3
    movsd -152(%rbp), %xmm4
    mulsd %xmm3, %xmm2
    mulsd %xmm4, %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    addsd 16(%rcx), %xmm0
    movsd %xmm0, 16(%rcx)
    
    movsd -80(%rbp), %xmm0
    movsd -88(%rbp), %xmm2
    movsd -104(%rbp), %xmm3
    mulsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd -136(%rbp), %xmm2
    movsd -144(%rbp), %xmm3
    movsd -160(%rbp), %xmm4
    mulsd %xmm3, %xmm2
    mulsd %xmm4, %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    addsd 24(%rcx), %xmm0
    movsd %xmm0, 24(%rcx)
    
    movsd -88(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    movsd -104(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    movsd half(%rip), %xmm2
    mulsd %xmm2, %xmm0
    movsd -80(%rbp), %xmm2
    mulsd %xmm2, %xmm0
    movsd -128(%rbp), %xmm2
    addsd %xmm2, %xmm0
    
    movsd -144(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    movsd -152(%rbp), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd -160(%rbp), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd half(%rip), %xmm3
    mulsd %xmm3, %xmm2
    movsd -136(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd -184(%rbp), %xmm3
    addsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    addsd 32(%rcx), %xmm0
    movsd %xmm0, 32(%rcx)
    
    jmp .next_face
    
.store_zero_flux:
    movq %r8, %rcx
    imulq $40, %rcx
    addq %rbx, %rcx
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rcx)
    movsd %xmm0, 8(%rcx)
    movsd %xmm0, 16(%rcx)
    movsd %xmm0, 24(%rcx)
    movsd %xmm0, 32(%rcx)
    
.next_face:
    incq %r8
    jmp .face_loop
    
.face_loop_end:
    addq $2048, %rsp
    popq %rbp
    retq
