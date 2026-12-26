.globl spark_faceflux
spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $2048, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q base
    mov %rdx, %r14              # shock base
    mov %rcx, %r15              # hybrid
    mov %r8, %rbx               # flux base
    
    # Store function parameters on stack
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    xor %r9, %r9                # face counter f
    
.Lface_loop:
    cmp %r12, %r9
    jg .Lface_done
    
    # Cell A = f-1, Cell B = f
    mov %r9, %r10
    dec %r10                    # A = f - 1
    mov %r9, %r11               # B = f
    
    # Load left state (Q+_A)
    # Calculate cell index for q array: q[7*(i+4)+v]
    mov %r10, %rax
    add $4, %rax                # A+4
    imul $56, %rax              # multiply by 7*8 for 7 doubles per cell
    
    # Store offsets for easier access
    mov %rax, -40(%rbp)         # base offset for cell A
    
    mov %r11, %rax
    add $4, %rax
    imul $56, %rax
    mov %rax, -48(%rbp)         # base offset for cell B
    
    # Load state values for left state (cell A)
    mov -40(%rbp), %rax
    movsd (%r13, %rax), %xmm0   # rho_A
    movsd 8(%r13, %rax), %xmm1  # u_A
    movsd 16(%r13, %rax), %xmm2 # v_A
    movsd 24(%r13, %rax), %xmm3 # w_A
    movsd 32(%r13, %rax), %xmm4 # p_A
    movsd 40(%r13, %rax), %xmm5 # gamma_A
    movsd 48(%r13, %rax), %xmm6 # eps_A
    
    # Store left state
    movsd %xmm0, -56(%rbp)      # rho_L
    movsd %xmm1, -64(%rbp)      # u_L
    movsd %xmm2, -72(%rbp)      # v_L
    movsd %xmm3, -80(%rbp)      # w_L
    movsd %xmm4, -88(%rbp)      # p_L
    movsd %xmm5, -96(%rbp)      # gamma_L
    movsd %xmm6, -104(%rbp)     # eps_L
    
    # Load state values for right state (cell B)
    mov -48(%rbp), %rax
    movsd (%r13, %rax), %xmm0   # rho_B
    movsd 8(%r13, %rax), %xmm1  # u_B
    movsd 16(%r13, %rax), %xmm2 # v_B
    movsd 24(%r13, %rax), %xmm3 # w_B
    movsd 32(%r13, %rax), %xmm4 # p_B
    movsd 40(%r13, %rax), %xmm5 # gamma_B
    movsd 48(%r13, %rax), %xmm6 # eps_B
    
    # Store right state
    movsd %xmm0, -112(%rbp)     # rho_R
    movsd %xmm1, -120(%rbp)     # u_R
    movsd %xmm2, -128(%rbp)     # v_R
    movsd %xmm3, -136(%rbp)     # w_R
    movsd %xmm4, -144(%rbp)     # p_R
    movsd %xmm5, -152(%rbp)     # gamma_R
    movsd %xmm6, -160(%rbp)     # eps_R
    
    # Apply density/pressure bounds
    movsd -16(%rbp), %xmm7      # smalldens
    movsd -56(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -56(%rbp)
    
    movsd -112(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -112(%rbp)
    
    movsd -24(%rbp), %xmm7      # smallpres
    movsd -88(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -88(%rbp)
    
    movsd -144(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -144(%rbp)
    
    # Check shock flag
    mov %r10, %rax
    add $1, %rax                # shock[A+1]
    cmpq $0, (%r14, %rax, 8)
    setne %al
    
    mov %r11, %rax
    add $1, %rax                # shock[B+1]
    cmpq $0, (%r14, %rax, 8)
    setne %dl
    
    or %al, %dl
    movzbl %dl, %r8d            # H flag
    
    # Compute sound speeds and wave speeds
    movsd -88(%rbp), %xmm0      # p_L
    movsd -56(%rbp), %xmm1      # rho_L
    divsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm1      # gamma_L
    mulsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0         # c_L
    movsd %xmm0, -168(%rbp)     # save c_L
    
    movsd -144(%rbp), %xmm0     # p_R
    movsd -112(%rbp), %xmm1     # rho_R
    divsd %xmm1, %xmm0
    movsd -152(%rbp), %xmm1     # gamma_R
    mulsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0         # c_R
    movsd %xmm0, -176(%rbp)     # save c_R
    
    # Compute S_L = min(u_L - c_L, u_R - c_R)
    movsd -64(%rbp), %xmm0      # u_L
    subsd -168(%rbp), %xmm0     # u_L - c_L
    
    movsd -120(%rbp), %xmm1     # u_R
    subsd -176(%rbp), %xmm1     # u_R - c_R
    
    minsd %xmm1, %xmm0
    movsd %xmm0, -184(%rbp)     # S_L
    
    # Compute S_R = max(u_L + c_L, u_R + c_R)
    movsd -64(%rbp), %xmm0      # u_L
    addsd -168(%rbp), %xmm0     # u_L + c_L
    
    movsd -120(%rbp), %xmm1     # u_R
    addsd -176(%rbp), %xmm1     # u_R + c_R
    
    maxsd %xmm1, %xmm0
    movsd %xmm0, -192(%rbp)     # S_R
    
    # Check for trivial density/pressure
    movsd -8(%rbp), %xmm7       # tiny
    movsd -56(%rbp), %xmm0      # rho_L
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jle .Lzero_flux
    
    comisd %xmm7, %xmm0
    jle .Lzero_flux
    
    movsd -88(%rbp), %xmm0      # p_L
    comisd %xmm1, %xmm0
    jle .Lzero_flux
    
    comisd %xmm7, %xmm0
    jle .Lzero_flux
    
    movsd -112(%rbp), %xmm0     # rho_R
    comisd %xmm1, %xmm0
    jle .Lzero_flux
    
    comisd %xmm7, %xmm0
    jle .Lzero_flux
    
    movsd -144(%rbp), %xmm0     # p_R
    comisd %xmm1, %xmm0
    jle .Lzero_flux
    
    comisd %xmm7, %xmm0
    jle .Lzero_flux
    
    # Compute F_L
    movsd -56(%rbp), %xmm0      # rho_L
    movsd -64(%rbp), %xmm1      # u_L
    mulsd %xmm1, %xmm0          # F_L[0] = rho_L * u_L
    movsd %xmm0, -200(%rbp)
    
    movsd -56(%rbp), %xmm0      # rho_L
    movsd -64(%rbp), %xmm1      # u_L
    movsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2          # u_L^2
    mulsd %xmm0, %xmm2          # rho_L * u_L^2
    movsd -88(%rbp), %xmm3      # p_L
    addsd %xmm3, %xmm2          # F_L[1] = rho_L * u_L^2 + p_L
    movsd %xmm2, -208(%rbp)
    
    movsd -56(%rbp), %xmm0      # rho_L
    movsd -64(%rbp), %xmm1      # u_L
    movsd -72(%rbp), %xmm2      # v_L
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2          # F_L[2] = rho_L * u_L * v_L
    movsd %xmm2, -216(%rbp)
    
    movsd -56(%rbp), %xmm0      # rho_L
    movsd -64(%rbp), %xmm1      # u_L
    movsd -80(%rbp), %xmm2      # w_L
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2          # F_L[3] = rho_L * u_L * w_L
    movsd %xmm2, -224(%rbp)
    
    # E_L = 0.5 * rho_L * |u_L|^2 + eps_L
    movsd -56(%rbp), %xmm0      # rho_L
    movsd -64(%rbp), %xmm1      # u_L
    movsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2          # u_L^2
    movsd -72(%rbp), %xmm3      # v_L
    movsd %xmm3, %xmm4
    mulsd %xmm3, %xmm4          # v_L^2
    addsd %xmm4, %xmm2          # u_L^2 + v_L^2
    movsd -80(%rbp), %xmm3      # w_L
    movsd %xmm3, %xmm4
    mulsd %xmm3, %xmm4          # w_L^2
    addsd %xmm4, %xmm2          # u_L^2 + v_L^2 + w_L^2
    mulsd %xmm0, %xmm2
    movsd .Lhalf(%rip), %xmm4
    mulsd %xmm4, %xmm2          # 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2)
    movsd -104(%rbp), %xmm4     # eps_L
    addsd %xmm4, %xmm2          # E_L
    
    movsd %xmm2, -232(%rbp)     # save E_L
    
    # F_L[4] = (E_L + p_L) * u_L
    movsd -232(%rbp), %xmm0     # E_L
    movsd -88(%rbp), %xmm1      # p_L
    addsd %xmm1, %xmm0          # E_L + p_L
    movsd -64(%rbp), %xmm1      # u_L
    mulsd %xmm1, %xmm0          # F_L[4]
    movsd %xmm0, -240(%rbp)
    
    # Compute F_R similarly
    movsd -112(%rbp), %xmm0     # rho_R
    movsd -120(%rbp), %xmm1     # u_R
    mulsd %xmm1, %xmm0
    movsd %xmm0, -248(%rbp)     # F_R[0]
    
    movsd -112(%rbp), %xmm0     # rho_R
    movsd -120(%rbp), %xmm1     # u_R
    movsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd -144(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -256(%rbp)     # F_R[1]
    
    movsd -112(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    movsd -128(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -264(%rbp)     # F_R[2]
    
    movsd -112(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    movsd -136(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -272(%rbp)     # F_R[3]
    
    # E_R
    movsd -112(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    movsd -128(%rbp), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd -136(%rbp), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    mulsd %xmm0, %xmm2
    movsd .Lhalf(%rip), %xmm4
    mulsd %xmm4, %xmm2
    movsd -160(%rbp), %xmm4
    addsd %xmm4, %xmm2
    movsd %xmm2, -280(%rbp)     # E_R
    
    # F_R[4]
    movsd -280(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -288(%rbp)     # F_R[4]
    
    # Select flux based on Riemann solution
    movsd -184(%rbp), %xmm0     # S_L
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .Luse_F_L               # if S_L >= 0, use F_L
    
    movsd -192(%rbp), %xmm0     # S_R
    comisd %xmm1, %xmm0
    jle .Luse_F_R               # if S_R <= 0, use F_R
    
    # Use star state flux
    # q* = (rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R) / (rho_R*(S_R-u_R) - rho_L*(S_L-u_L))
    
    movsd -112(%rbp), %xmm0     # rho_R
    movsd -120(%rbp), %xmm1     # u_R
    movsd -192(%rbp), %xmm2     # S_R
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1          # rho_R*u_R*(S_R-u_R)
    
    movsd -56(%rbp), %xmm0      # rho_L
    movsd -64(%rbp), %xmm2      # u_L
    movsd -184(%rbp), %xmm3     # S_L
    subsd %xmm2, %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2          # rho_L*u_L*(S_L-u_L)
    
    subsd %xmm2, %xmm1
    
    movsd -88(%rbp), %xmm2      # p_L
    movsd -144(%rbp), %xmm3     # p_R
    subsd %xmm3, %xmm2
    addsd %xmm2, %xmm1          # numerator
    
    movsd -112(%rbp), %xmm0     # rho_R
    movsd -192(%rbp), %xmm2     # S_R
    movsd -120(%rbp), %xmm3     # u_R
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm0          # rho_R*(S_R-u_R)
    
    movsd -56(%rbp), %xmm2      # rho_L
    movsd -184(%rbp), %xmm3     # S_L
    movsd -64(%rbp), %xmm4      # u_L
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2          # rho_L*(S_L-u_L)
    
    subsd %xmm2, %xmm0          # denominator
    
    divsd %xmm0, %xmm1
    movsd %xmm1, -296(%rbp)     # q*
    
    # For hybrid flag check
    cmp $0, %r8d
    je .Lhllc_solve
    
    # HLL solver if hybrid and shock
    movsd -184(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jg .Lhll_L
    
    movsd -192(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jl .Lhll_R
    
    # HLL middle flux
    movsd -192(%rbp), %xmm0
    movsd -200(%rbp), %xmm1
    mulsd %xmm0, %xmm1          # S_R * F_L[0]
    
    movsd -184(%rbp), %xmm2
    movsd -248(%rbp), %xmm3
    mulsd %xmm2, %xmm3          # S_L * F_R[0]
    
    subsd %xmm3, %xmm1
    
    movsd -192(%rbp), %xmm2
    movsd -184(%rbp), %xmm3
    subsd %xmm3, %xmm2
    
    divsd %xmm2, %xmm1
    
    movsd -112(%rbp), %xmm2     # rho_R
    movsd -56(%rbp), %xmm3      # rho_L
    subsd %xmm3, %xmm2
    movsd -120(%rbp), %xmm3
    movsd -64(%rbp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    movsd -192(%rbp), %xmm2
    movsd -184(%rbp), %xmm4
    subsd %xmm4, %xmm2
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm1, -304(%rbp)
    
    jmp .Lflux_selected
    
.Lhll_L:
    movsd -200(%rbp), %xmm0
    jmp .Lstore_selected
    
.Lhll_R:
    movsd -248(%rbp), %xmm0
    jmp .Lstore_selected
    
.Lhllc_solve:
    # HLLC solver
    movsd -296(%rbp), %xmm0     # q*
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .Lstar_L_state
    
    # Use star R state
    movsd -184(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jl .Luse_F_R
    jmp .Lflux_selected
    
.Lstar_L_state:
    # Use star L state
    movsd -184(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .Luse_F_L
    jmp .Lflux_selected
    
.Luse_F_L:
    movsd -200(%rbp), %xmm0
    movsd %xmm0, -304(%rbp)     # flux[0]
    movsd -208(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)     # flux[1]
    movsd -216(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)     # flux[2]
    movsd -224(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)     # flux[3]
    movsd -240(%rbp), %xmm0
    movsd %xmm0, -336(%rbp)     # flux[4]
    jmp .Lflux_selected
    
.Luse_F_R:
    movsd -248(%rbp), %xmm0
    movsd %xmm0, -304(%rbp)
    movsd -256(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    movsd -264(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, -336(%rbp)
    
.Lflux_selected:
    # Add artificial viscosity
    movsd -32(%rbp), %xmm0      # cvisc
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .Lno_visc
    
    movsd -64(%rbp), %xmm1      # u_L
    movsd -120(%rbp), %xmm2     # u_R
    subsd %xmm2, %xmm1
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jle .Lno_visc
    
    # nu = cvisc * (u_L - u_R)
    mulsd %xmm0, %xmm1
    movsd %xmm1, -344(%rbp)     # nu
    
    # Add to flux components
    movsd -56(%rbp), %xmm0      # rho_L
    movsd -344(%rbp), %xmm2     # nu
    mulsd %xmm2, %xmm0
    movsd -304(%rbp), %xmm3
    addsd %xmm0, %xmm3
    movsd %xmm3, -304(%rbp)
    
.Lno_visc:
    # Store flux to output array
    mov %r9, %rax
    imul $40, %rax              # 5*f*8
    
    lea (%rbx, %rax), %r10
    
    movsd -304(%rbp), %xmm0
    movsd %xmm0, (%r10)         # flux[5*f+0]
    
    movsd -312(%rbp), %xmm0
    movsd %xmm0, 8(%r10)        # flux[5*f+1]
    
    movsd -320(%rbp), %xmm0
    movsd %xmm0, 16(%r10)       # flux[5*f+2]
    
    movsd -328(%rbp), %xmm0
    movsd %xmm0, 24(%r10)       # flux[5*f+3]
    
    movsd -336(%rbp), %xmm0
    movsd %xmm0, 32(%r10)       # flux[5*f+4]
    
    inc %r9
    jmp .Lface_loop
    
.Lzero_flux:
    # Store zero flux
    mov %r9, %rax
    imul $40, %rax
    lea (%rbx, %rax), %r10
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10)
    movsd %xmm0, 8(%r10)
    movsd %xmm0, 16(%r10)
    movsd %xmm0, 24(%r10)
    movsd %xmm0, 32(%r10)
    
    inc %r9
    jmp .Lface_loop
    
.Lstore_selected:
    movsd %xmm0, -304(%rbp)
    jmp .Lflux_selected
    
.Lface_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    leave
    ret

.section .rodata
.Lhalf:     .double 0.5
