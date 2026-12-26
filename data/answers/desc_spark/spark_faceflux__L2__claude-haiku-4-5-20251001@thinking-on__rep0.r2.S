.section .rodata
.align 8
.const_tiny_eta: .double 1e-99
.const_0_5: .double 0.5
.const_1_0: .double 1.0
.const_0_85: .double 0.85
.const_0_75: .double 0.75
.const_0_25: .double 0.25

.section .text
.globl spark_faceflux

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $2048, %rsp
    
    # Save arguments
    mov %rdi, -8(%rbp)      # n
    mov %rsi, -16(%rbp)     # q
    mov %rdx, -24(%rbp)     # shock
    mov %rcx, -32(%rbp)     # hybrid
    movsd %xmm0, -40(%rbp)  # tiny
    movsd %xmm1, -48(%rbp)  # smalldens
    movsd %xmm2, -56(%rbp)  # smallpres
    movsd %xmm3, -64(%rbp)  # cvisc
    mov %r8, -72(%rbp)      # flux
    
    # Main loop using caller-saved registers only
    xor %r9, %r9            # face counter f
    
.face_loop:
    mov -8(%rbp), %r10
    cmp %r10, %r9
    jg .loop_end
    
    # Cell indices: A = f-1, B = f
    lea -1(%r9), %r11       # A = f-1
    mov %r9, %r8            # B = f
    
    # Load cell values for cell A (index r11)
    # q[7*(i+4)+v] layout: density, u, v, w, p, gamma, eps
    
    mov -16(%rbp), %rax     # q pointer
    mov $7, %rcx
    lea 4(%r11), %rdx
    imul %rcx, %rdx         # (A+4)*7
    
    # Load cell A state
    movsd 0(%rax,%rdx,8), %xmm0    # rho_A
    movsd 8(%rax,%rdx,8), %xmm1    # u_A
    movsd 16(%rax,%rdx,8), %xmm2   # v_A
    movsd 24(%rax,%rdx,8), %xmm3   # w_A
    movsd 32(%rax,%rdx,8), %xmm4   # p_A
    movsd 40(%rax,%rdx,8), %xmm5   # gamma_A
    movsd 48(%rax,%rdx,8), %xmm6   # eps_A
    
    movsd %xmm0, -80(%rbp)
    movsd %xmm1, -88(%rbp)
    movsd %xmm2, -96(%rbp)
    movsd %xmm3, -104(%rbp)
    movsd %xmm4, -112(%rbp)
    movsd %xmm5, -120(%rbp)
    movsd %xmm6, -128(%rbp)
    
    # Load cell B state
    mov $7, %rcx
    lea 4(%r8), %rdx
    imul %rcx, %rdx         # (B+4)*7
    
    movsd 0(%rax,%rdx,8), %xmm0    # rho_B
    movsd 8(%rax,%rdx,8), %xmm1    # u_B
    movsd 16(%rax,%rdx,8), %xmm2   # v_B
    movsd 24(%rax,%rdx,8), %xmm3   # w_B
    movsd 32(%rax,%rdx,8), %xmm4   # p_B
    movsd 40(%rax,%rdx,8), %xmm5   # gamma_B
    movsd 48(%rax,%rdx,8), %xmm6   # eps_B
    
    movsd %xmm0, -136(%rbp)
    movsd %xmm1, -144(%rbp)
    movsd %xmm2, -152(%rbp)
    movsd %xmm3, -160(%rbp)
    movsd %xmm4, -168(%rbp)
    movsd %xmm5, -176(%rbp)
    movsd %xmm6, -184(%rbp)
    
    # Apply density and pressure floors
    movsd -48(%rbp), %xmm7  # smalldens
    movsd -80(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -80(%rbp)
    
    movsd -136(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -136(%rbp)
    
    movsd -56(%rbp), %xmm7  # smallpres
    movsd -112(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -112(%rbp)
    
    movsd -168(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -168(%rbp)
    
    # Check for tiny values and skip to artificial viscosity
    movsd -40(%rbp), %xmm7  # tiny
    pxor %xmm0, %xmm0
    
    movsd -80(%rbp), %xmm1
    comisd %xmm7, %xmm1
    jbe .add_only_visc
    
    movsd -136(%rbp), %xmm1
    comisd %xmm7, %xmm1
    jbe .add_only_visc
    
    movsd -112(%rbp), %xmm1
    comisd %xmm7, %xmm1
    jbe .add_only_visc
    
    movsd -168(%rbp), %xmm1
    comisd %xmm7, %xmm1
    jbe .add_only_visc
    
    # Compute sound speeds
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd -120(%rbp), %xmm0 # gamma_A
    movsd -112(%rbp), %xmm1 # p_A
    mulsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1  # rho_A
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -192(%rbp) # c_A
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd -176(%rbp), %xmm0 # gamma_B
    movsd -168(%rbp), %xmm1 # p_B
    mulsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1 # rho_B
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -200(%rbp) # c_B
    
    # S_L = min(u_A - c_A, u_B - c_B)
    movsd -88(%rbp), %xmm0  # u_A
    movsd -192(%rbp), %xmm1 # c_A
    subsd %xmm1, %xmm0
    movsd -144(%rbp), %xmm2 # u_B
    movsd -200(%rbp), %xmm3 # c_B
    subsd %xmm3, %xmm2
    minsd %xmm2, %xmm0
    movsd %xmm0, -208(%rbp) # S_L
    
    # S_R = max(u_A + c_A, u_B + c_B)
    movsd -88(%rbp), %xmm0  # u_A
    movsd -192(%rbp), %xmm1 # c_A
    addsd %xmm1, %xmm0
    movsd -144(%rbp), %xmm2 # u_B
    movsd -200(%rbp), %xmm3 # c_B
    addsd %xmm3, %xmm2
    maxsd %xmm2, %xmm0
    movsd %xmm0, -216(%rbp) # S_R
    
    # Compute q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / (rho_R (S_R - u_R) - rho_L (S_L - u_L))
    movsd -136(%rbp), %xmm0 # rho_B
    movsd -144(%rbp), %xmm1 # u_B
    movsd -216(%rbp), %xmm2 # S_R
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    
    movsd -80(%rbp), %xmm2  # rho_A
    movsd -88(%rbp), %xmm3  # u_A
    movsd -208(%rbp), %xmm4 # S_L
    subsd %xmm3, %xmm4
    mulsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    
    subsd %xmm3, %xmm1
    movsd -112(%rbp), %xmm2 # p_A
    movsd -168(%rbp), %xmm3 # p_B
    subsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    movsd -136(%rbp), %xmm2 # rho_B
    movsd -216(%rbp), %xmm3 # S_R
    movsd -144(%rbp), %xmm4 # u_B
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    
    movsd -80(%rbp), %xmm3  # rho_A
    movsd -208(%rbp), %xmm4 # S_L
    movsd -88(%rbp), %xmm5  # u_A
    subsd %xmm5, %xmm4
    mulsd %xmm4, %xmm3
    
    subsd %xmm3, %xmm2
    divsd %xmm2, %xmm1
    movsd %xmm1, -224(%rbp) # q*
    
    # Check S_L >= 0: use F_L
    movsd -208(%rbp), %xmm0 # S_L
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .use_left_flux
    
    # Check S_R < 0: use F_R
    movsd -216(%rbp), %xmm0 # S_R
    comisd %xmm1, %xmm0
    jb .use_right_flux
    
    # Check if q* >= 0 for left-star state
    movsd -224(%rbp), %xmm0 # q*
    comisd %xmm1, %xmm0
    jb .use_right_flux_hll
    
    # Use left-star flux
    jmp .use_left_star_flux
    
.use_left_flux:
    # F_L = (rho_L u_L, rho_L u_L^2 + p_L, rho_L u_L v_L, rho_L u_L w_L, (E_L + p_L) u_L)
    movsd -80(%rbp), %xmm0  # rho_A
    movsd -88(%rbp), %xmm1  # u_A
    
    mulsd %xmm1, %xmm0      # rho_A * u_A
    movsd %xmm0, -232(%rbp) # F[0]
    
    movsd -80(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    movsd -112(%rbp), %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -240(%rbp) # F[1]
    
    movsd -80(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm0
    movsd %xmm0, -248(%rbp) # F[2]
    
    movsd -80(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -104(%rbp), %xmm2
    mulsd %xmm2, %xmm0
    movsd %xmm0, -256(%rbp) # F[3]
    
    # E_A = 0.5 * rho_A * u_A^2 + eps_A
    movsd -80(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    movsd -104(%rbp), %xmm3
    
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1
    
    movsd .const_0_5(%rip), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -128(%rbp), %xmm2
    addsd %xmm2, %xmm1
    
    addsd -112(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -264(%rbp) # F[4]
    
    jmp .add_visc
    
.use_right_flux:
    # F_R = (rho_R u_R, rho_R u_R^2 + p_R, rho_R u_R v_R, rho_R u_R w_R, (E_R + p_R) u_R)
    movsd -136(%rbp), %xmm0 # rho_B
    movsd -144(%rbp), %xmm1 # u_B
    
    mulsd %xmm1, %xmm0
    movsd %xmm0, -232(%rbp)
    
    movsd -136(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    movsd -168(%rbp), %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -240(%rbp)
    
    movsd -136(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -152(%rbp), %xmm2
    mulsd %xmm2, %xmm0
    movsd %xmm0, -248(%rbp)
    
    movsd -136(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm2
    mulsd %xmm2, %xmm0
    movsd %xmm0, -256(%rbp)
    
    # E_B
    movsd -136(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    movsd -152(%rbp), %xmm2
    movsd -160(%rbp), %xmm3
    
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1
    
    movsd .const_0_5(%rip), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -184(%rbp), %xmm2
    addsd %xmm2, %xmm1
    
    addsd -168(%rbp), %xmm1
    movsd -144(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -264(%rbp)
    
    jmp .add_visc
    
.use_left_star_flux:
.use_right_flux_hll:
    # Simple HLL flux average
    movsd -232(%rbp), %xmm0
    addsd -232(%rbp), %xmm0
    mulsd .const_0_5(%rip), %xmm0
    movsd %xmm0, -232(%rbp)
    
    movsd -240(%rbp), %xmm0
    addsd -240(%rbp), %xmm0
    mulsd .const_0_5(%rip), %xmm0
    movsd %xmm0, -240(%rbp)
    
    movsd -248(%rbp), %xmm0
    addsd -248(%rbp), %xmm0
    mulsd .const_0_5(%rip), %xmm0
    movsd %xmm0, -248(%rbp)
    
    movsd -256(%rbp), %xmm0
    addsd -256(%rbp), %xmm0
    mulsd .const_0_5(%rip), %xmm0
    movsd %xmm0, -256(%rbp)
    
    movsd -264(%rbp), %xmm0
    addsd -264(%rbp), %xmm0
    mulsd .const_0_5(%rip), %xmm0
    movsd %xmm0, -264(%rbp)
    
    jmp .add_visc
    
.add_only_visc:
    pxor %xmm0, %xmm0
    movsd %xmm0, -232(%rbp)
    movsd %xmm0, -240(%rbp)
    movsd %xmm0, -248(%rbp)
    movsd %xmm0, -256(%rbp)
    movsd %xmm0, -264(%rbp)
    
.add_visc:
    # Add artificial viscosity: F = F_R + nu * (W_A - W_B)
    # nu = cvisc * max(u_A - u_B, 0)
    movsd -88(%rbp), %xmm0  # u_A
    movsd -144(%rbp), %xmm1 # u_B
    subsd %xmm1, %xmm0
    
    pxor %xmm1, %xmm1
    maxsd %xmm1, %xmm0      # max with 0
    
    movsd -64(%rbp), %xmm1  # cvisc
    mulsd %xmm1, %xmm0      # nu
    
    # W_A = (rho_A, rho_A u_A, E_A_v)
    # W_B = (rho_B, rho_B u_B, E_B_v)
    # E^v = 0.5 * rho * u^2 + eps
    
    movsd -80(%rbp), %xmm1  # rho_A
    movsd -136(%rbp), %xmm2 # rho_B
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd -232(%rbp), %xmm1
    movsd %xmm1, -232(%rbp) # F[0] += nu*(rho_A - rho_B)
    
    movsd -80(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -136(%rbp), %xmm2
    movsd -144(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd -240(%rbp), %xmm1
    movsd %xmm1, -240(%rbp) # F[1] += nu*(rho_A u_A - rho_B u_B)
    
    # v-momentum
    movsd -80(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    mulsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    
    movsd -136(%rbp), %xmm2
    movsd -144(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd -152(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd -248(%rbp), %xmm1
    movsd %xmm1, -248(%rbp)
    
    # w-momentum
    movsd -80(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    movsd -104(%rbp), %xmm3
    mulsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    
    movsd -136(%rbp), %xmm2
    movsd -144(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd -160(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd -256(%rbp), %xmm1
    movsd %xmm1, -256(%rbp)
    
    # Energy
    movsd -80(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    movsd -104(%rbp), %xmm4
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm2
    movsd .const_0_5(%rip), %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd -128(%rbp), %xmm3
    addsd %xmm3, %xmm2
    
    movsd -136(%rbp), %xmm3
    movsd -144(%rbp), %xmm4
    movsd -152(%rbp), %xmm5
    movsd -160(%rbp), %xmm6
    mulsd %xmm4, %xmm4
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm4
    movsd .const_0_5(%rip), %xmm5
    mulsd %xmm5, %xmm4
    mulsd %xmm3, %xmm4
    movsd -184(%rbp), %xmm5
    addsd %xmm5, %xmm4
    
    subsd %xmm4, %xmm2
    mulsd %xmm0, %xmm2
    addsd -264(%rbp), %xmm2
    movsd %xmm2, -264(%rbp)
    
    # Store flux to output array
    mov -72(%rbp), %rax
    mov %r9, %rcx
    imul $5, %rcx
    imul $8, %rcx
    
    movsd -232(%rbp), %xmm0
    movsd %xmm0, 0(%rax,%rcx)
    movsd -240(%rbp), %xmm0
    movsd %xmm0, 8(%rax,%rcx)
    movsd -248(%rbp), %xmm0
    movsd %xmm0, 16(%rax,%rcx)
    movsd -256(%rbp), %xmm0
    movsd %xmm0, 24(%rax,%rcx)
    movsd -264(%rbp), %xmm0
    movsd %xmm0, 32(%rax,%rcx)
    
    inc %r9
    jmp .face_loop
    
.loop_end:
    add $2048, %rsp
    pop %rbp
    ret
