.globl ni_faceflux
.text

ni_faceflux:
    # Arguments (System V x86-64):
    # rdi = long n
    # rsi = const double *q
    # rdx = const long *shock
    # rcx = long hybrid
    # xmm0 = double tiny
    # xmm1 = double smalldens
    # xmm2 = double smallpres
    # xmm3 = double cvisc
    # r8 (stack) = double *flux (8th argument, at 8(%rsp) before any push)
    
    push %rbp
    mov %rsp, %rbp
    
    # Save the flux pointer before we modify rsp
    mov 16(%rsp), %r8       # flux pointer from stack (after return addr and rbp)
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $512, %rsp
    and $-16, %rsp
    
    # Save arguments on stack for later use
    mov %rdi, -560(%rbp)    # n
    mov %rsi, -568(%rbp)    # q
    mov %rdx, -576(%rbp)    # shock
    mov %rcx, -584(%rbp)    # hybrid
    mov %r8, -592(%rbp)     # flux
    movsd %xmm0, -600(%rbp) # tiny
    movsd %xmm1, -608(%rbp) # smalldens
    movsd %xmm2, -616(%rbp) # smallpres
    movsd %xmm3, -624(%rbp) # cvisc
    
    xor %r8d, %r8d          # f = 0
    mov -560(%rbp), %r15    # n
    
.face_loop:
    cmp %r15, %r8
    jg .done
    
    # Cells: A = f-1, B = f
    mov %r8, %r9
    sub $1, %r9             # A = f - 1
    mov %r8, %r10           # B = f
    
    mov -568(%rbp), %r14    # q pointer
    
    # Load cell A (index A+3 in q array, 7 doubles per cell)
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax          # 7 * 8 bytes
    
    movsd (%r14, %rax), %xmm4       # rho_A
    movsd 8(%r14, %rax), %xmm5      # u_A
    movsd 16(%r14, %rax), %xmm6     # v_A
    movsd 24(%r14, %rax), %xmm7     # w_A
    movsd 32(%r14, %rax), %xmm8     # p_A
    movsd 40(%r14, %rax), %xmm9     # gamma_A
    movsd 48(%r14, %rax), %xmm10    # eps_A
    
    # Store cell A state
    movsd %xmm4, -152(%rbp)  # rho_A
    movsd %xmm5, -160(%rbp)  # u_A
    movsd %xmm6, -168(%rbp)  # v_A
    movsd %xmm7, -176(%rbp)  # w_A
    movsd %xmm8, -184(%rbp)  # p_A
    movsd %xmm9, -192(%rbp)  # gamma_A
    movsd %xmm10, -200(%rbp) # eps_A
    
    # Load cell B (index B+3 in q array)
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%r14, %rax), %xmm4       # rho_B
    movsd 8(%r14, %rax), %xmm5      # u_B
    movsd 16(%r14, %rax), %xmm6     # v_B
    movsd 24(%r14, %rax), %xmm7     # w_B
    movsd 32(%r14, %rax), %xmm8     # p_B
    movsd 40(%r14, %rax), %xmm9     # gamma_B
    movsd 48(%r14, %rax), %xmm10    # eps_B
    
    # Store cell B state
    movsd %xmm4, -208(%rbp)  # rho_B
    movsd %xmm5, -216(%rbp)  # u_B
    movsd %xmm6, -224(%rbp)  # v_B
    movsd %xmm7, -232(%rbp)  # w_B
    movsd %xmm8, -240(%rbp)  # p_B
    movsd %xmm9, -248(%rbp)  # gamma_B
    movsd %xmm10, -256(%rbp) # eps_B
    
    # Apply floor: max with smalldens for rho, smallpres for p
    movsd -608(%rbp), %xmm0  # smalldens
    movsd -616(%rbp), %xmm1  # smallpres
    
    movsd -152(%rbp), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, -152(%rbp)
    
    movsd -184(%rbp), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, -184(%rbp)
    
    movsd -208(%rbp), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, -208(%rbp)
    
    movsd -240(%rbp), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, -240(%rbp)
    
    # Check if shock cell: H = (shock[f] != 0) or (shock[f+1] != 0)
    mov -576(%rbp), %r11    # shock pointer
    xor %r9d, %r9d          # H = 0
    
    mov %r8, %rax
    add $1, %rax            # shock[f+1]
    cmp $0, (%r11, %rax, 8)
    jne .set_shock
    
    mov %r8, %rax           # shock[f]
    cmp $0, (%r11, %rax, 8)
    je .no_shock
    
.set_shock:
    mov $1, %r9d            # H = 1
    
.no_shock:
    mov %r9d, -264(%rbp)    # H
    
    # Load states for Riemann solve
    movsd -152(%rbp), %xmm0  # rho_L = rho_A
    movsd -160(%rbp), %xmm1  # u_L = u_A
    movsd -168(%rbp), %xmm2  # v_L = v_A
    movsd -176(%rbp), %xmm3  # w_L = w_A
    movsd -184(%rbp), %xmm4  # p_L = p_A
    movsd -192(%rbp), %xmm5  # gamma_L = gamma_A
    movsd -200(%rbp), %xmm6  # eps_L = eps_A
    
    movsd -208(%rbp), %xmm7  # rho_R = rho_B
    movsd -216(%rbp), %xmm8  # u_R = u_B
    movsd -224(%rbp), %xmm9  # v_R = v_B
    movsd -232(%rbp), %xmm10 # w_R = w_B
    movsd -240(%rbp), %xmm11 # p_R = p_B
    movsd -248(%rbp), %xmm12 # gamma_R = gamma_B
    movsd -256(%rbp), %xmm13 # eps_R = eps_B
    
    movsd %xmm0, -272(%rbp)
    movsd %xmm1, -280(%rbp)
    movsd %xmm2, -288(%rbp)
    movsd %xmm3, -296(%rbp)
    movsd %xmm4, -304(%rbp)
    movsd %xmm5, -312(%rbp)
    movsd %xmm6, -320(%rbp)
    movsd %xmm7, -328(%rbp)
    movsd %xmm8, -336(%rbp)
    movsd %xmm9, -344(%rbp)
    movsd %xmm10, -352(%rbp)
    movsd %xmm11, -360(%rbp)
    movsd %xmm12, -368(%rbp)
    movsd %xmm13, -376(%rbp)
    
    # Check tiny threshold
    movsd -600(%rbp), %xmm14 # tiny
    
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    
    comisd %xmm0, %xmm14
    ja .zero_flux_now
    comisd %xmm4, %xmm14
    ja .zero_flux_now
    comisd %xmm7, %xmm14
    ja .zero_flux_now
    comisd %xmm11, %xmm14
    ja .zero_flux_now
    
    # Compute sound speeds: c = sqrt(gamma * p / rho)
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14     # gamma_L * p_L
    divsd %xmm0, %xmm14     # / rho_L
    sqrtsd %xmm14, %xmm14   # c_L
    movsd %xmm14, -384(%rbp)
    
    movsd %xmm12, %xmm14
    mulsd %xmm11, %xmm14    # gamma_R * p_R
    divsd %xmm7, %xmm14     # / rho_R
    sqrtsd %xmm14, %xmm14   # c_R
    movsd %xmm14, -392(%rbp)
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd -384(%rbp), %xmm14
    movsd %xmm1, %xmm15
    subsd %xmm14, %xmm15    # u_L - c_L
    
    movsd -392(%rbp), %xmm14
    movsd %xmm8, %xmm0
    subsd %xmm14, %xmm0     # u_R - c_R
    
    comisd %xmm15, %xmm0
    jbe .s_l_is_right
    movsd %xmm15, -400(%rbp) # S_L
    jmp .s_l_done
.s_l_is_right:
    movsd %xmm0, -400(%rbp)
.s_l_done:
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd -384(%rbp), %xmm14
    movsd %xmm1, %xmm15
    addsd %xmm14, %xmm15    # u_L + c_L
    
    movsd -392(%rbp), %xmm14
    movsd %xmm8, %xmm0
    addsd %xmm14, %xmm0     # u_R + c_R
    
    comisd %xmm0, %xmm15
    jae .s_r_is_left
    movsd %xmm0, -408(%rbp)
    jmp .s_r_done
.s_r_is_left:
    movsd %xmm15, -408(%rbp)
.s_r_done:
    
    # Compute q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / (rho_R (S_R - u_R) - rho_L (S_L - u_L))
    movsd -408(%rbp), %xmm0
    movsd %xmm8, %xmm1
    subsd %xmm1, %xmm0     # S_R - u_R
    movsd %xmm7, %xmm1
    mulsd %xmm8, %xmm1     # rho_R * u_R
    mulsd %xmm0, %xmm1     # rho_R * u_R * (S_R - u_R)
    
    movsd -400(%rbp), %xmm0
    movsd %xmm1, %xmm2
    subsd %xmm1, %xmm0     # S_L - u_L
    movsd %xmm0, %xmm3
    movsd %xmm0, %xmm1
    subsd %xmm1, %xmm0     # S_L - u_L (recalculate)
    
    movsd -400(%rbp), %xmm0
    movsd -280(%rbp), %xmm1
    subsd %xmm1, %xmm0     # S_L - u_L
    movsd -272(%rbp), %xmm2
    movsd -280(%rbp), %xmm3
    mulsd %xmm3, %xmm2     # rho_L * u_L
    mulsd %xmm0, %xmm2     # rho_L * u_L * (S_L - u_L)
    
    movsd %xmm2, %xmm4
    movsd -328(%rbp), %xmm0
    movsd -336(%rbp), %xmm1
    subsd %xmm1, %xmm0     # S_R - u_R
    movsd -328(%rbp), %xmm1
    movsd -336(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    
    subsd %xmm4, %xmm1     # numerator part
    movsd -304(%rbp), %xmm0
    addsd %xmm0, %xmm1     # + p_L
    movsd -360(%rbp), %xmm0
    subsd %xmm0, %xmm1     # - p_R: this is the numerator
    
    # Denominator: rho_R (S_R - u_R) - rho_L (S_L - u_L)
    movsd -408(%rbp), %xmm0
    movsd -336(%rbp), %xmm2
    subsd %xmm2, %xmm0     # S_R - u_R
    movsd -328(%rbp), %xmm2
    mulsd %xmm0, %xmm2     # rho_R * (S_R - u_R)
    
    movsd -400(%rbp), %xmm0
    movsd -280(%rbp), %xmm3
    subsd %xmm3, %xmm0     # S_L - u_L
    movsd -272(%rbp), %xmm3
    mulsd %xmm0, %xmm3     # rho_L * (S_L - u_L)
    
    subsd %xmm3, %xmm2     # denominator
    divsd %xmm2, %xmm1     # q*
    movsd %xmm1, -416(%rbp)
    
    # Determine flux based on wave pattern
    movsd -400(%rbp), %xmm0 # S_L
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .check_qstar
    
    # S_L > 0: F = F_L
    jmp .compute_fl_flux
    
.check_qstar:
    movsd -416(%rbp), %xmm0 # q*
    comisd %xmm1, %xmm0
    jbe .check_sr
    
    # q* >= 0: approximate with F_L
    jmp .compute_fl_flux
    
.check_sr:
    movsd -408(%rbp), %xmm0 # S_R
    comisd %xmm1, %xmm0
    jbe .compute_fr_flux
    
    # S_R > 0: approximate with F_R
    jmp .compute_fr_flux
    
.compute_fl_flux:
    # Use left state for flux computation
    movsd -272(%rbp), %xmm0  # rho_L
    movsd -280(%rbp), %xmm1  # u_L
    movsd -288(%rbp), %xmm2  # v_L
    movsd -296(%rbp), %xmm3  # w_L
    movsd -304(%rbp), %xmm4  # p_L
    movsd -320(%rbp), %xmm5  # eps_L
    
    jmp .compute_flux_common
    
.compute_fr_flux:
    # Use right state for flux computation
    movsd -328(%rbp), %xmm0  # rho_R
    movsd -336(%rbp), %xmm1  # u_R
    movsd -344(%rbp), %xmm2  # v_R
    movsd -352(%rbp), %xmm3  # w_R
    movsd -360(%rbp), %xmm4  # p_R
    movsd -376(%rbp), %xmm5  # eps_R
    
.compute_flux_common:
    # rho, u, v, w, p, eps in xmm0-xmm5
    # Compute flux components
    
    # F[0] = rho * u
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -424(%rbp)
    
    # F[1] = rho * u * u + p
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, -432(%rbp)
    
    # F[2] = rho * u * v
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, -440(%rbp)
    
    # F[3] = rho * u * w
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -448(%rbp)
    
    # E = 0.5 * rho * u^2 + eps
    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6
    movsd %xmm6, %xmm7
    movsd .LC_half(%rip), %xmm6
    mulsd %xmm6, %xmm7
    addsd %xmm5, %xmm7     # E
    
    # F[4] = (E + p) * u
    movsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -456(%rbp)
    
    # Store state for viscosity
    movsd %xmm0, -464(%rbp) # rho used
    movsd %xmm1, -472(%rbp) # u used
    movsd %xmm4, -480(%rbp) # p used
    
    jmp .add_viscosity
    
.zero_flux_now:
    xorpd %xmm0, %xmm0
    movsd %xmm0, -424(%rbp)
    movsd %xmm0, -432(%rbp)
    movsd %xmm0, -440(%rbp)
    movsd %xmm0, -448(%rbp)
    movsd %xmm0, -456(%rbp)
    
.add_viscosity:
    # Artificial viscosity: nu = C_v * max(u_A - u_B, 0)
    movsd -624(%rbp), %xmm0  # cvisc
    movsd -160(%rbp), %xmm1  # u_A
    movsd -216(%rbp), %xmm2  # u_B
    subsd %xmm2, %xmm1      # u_A - u_B
    
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jbe .no_viscosity_term
    
    mulsd %xmm0, %xmm1      # nu = C_v * (u_A - u_B)
    movsd %xmm1, -488(%rbp) # nu
    
    # Compute W_A and W_B, then add nu * (W_A - W_B)
    movsd -152(%rbp), %xmm0  # rho_A
    movsd -160(%rbp), %xmm1  # u_A
    movsd -168(%rbp), %xmm2  # v_A
    movsd -176(%rbp), %xmm3  # w_A
    movsd -200(%rbp), %xmm4  # eps_A
    
    # E_A = 0.5 * rho_A * u_A^2 + eps_A
    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, %xmm6
    movsd .LC_half(%rip), %xmm5
    mulsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    
    # W_A components
    movsd %xmm0, -496(%rbp) # W_A[0] = rho_A
    movsd %xmm1, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, -504(%rbp) # W_A[1] = rho_A * u_A
    movsd %xmm2, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, -512(%rbp) # W_A[2] = rho_A * v_A
    movsd %xmm3, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, -520(%rbp) # W_A[3] = rho_A * w_A (not used in our computation)
    movsd %xmm6, -528(%rbp) # W_A[4] = E_A
    
    # W_B components
    movsd -208(%rbp), %xmm0  # rho_B
    movsd -216(%rbp), %xmm1  # u_B
    movsd -224(%rbp), %xmm2  # v_B
    movsd -232(%rbp), %xmm3  # w_B
    movsd -256(%rbp), %xmm4  # eps_B
    
    # E_B = 0.5 * rho_B * u_B^2 + eps_B
    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, %xmm6
    movsd .LC_half(%rip), %xmm5
    mulsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    
    # Compute differences and apply nu
    movsd -496(%rbp), %xmm1  # W_A[0]
    subsd %xmm0, %xmm1       # W_A[0] - W_B[0]
    movsd -488(%rbp), %xmm4  # nu
    mulsd %xmm4, %xmm1
    movsd -424(%rbp), %xmm5
    addsd %xmm1, %xmm5
    movsd %xmm5, -424(%rbp)
    
    movsd -504(%rbp), %xmm1  # W_A[1]
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    subsd %xmm2, %xmm1       # W_A[1] - W_B[1]
    movsd -488(%rbp), %xmm4
    mulsd %xmm4, %xmm1
    movsd -432(%rbp), %xmm5
    addsd %xmm1, %xmm5
    movsd %xmm5, -432(%rbp)
    
    movsd -528(%rbp), %xmm1  # W_A[4]
    subsd %xmm6, %xmm1       # W_A[4] - W_B[4]
    movsd -488(%rbp), %xmm4
    mulsd %xmm4, %xmm1
    movsd -456(%rbp), %xmm5
    addsd %xmm1, %xmm5
    movsd %xmm5, -456(%rbp)
    
.no_viscosity_term:
    # Store flux to output array
    mov -592(%rbp), %r11    # flux pointer
    mov %r8, %rax
    imul $40, %rax          # 5 * 8 bytes per face
    
    movsd -424(%rbp), %xmm0
    movsd %xmm0, (%r11, %rax)
    
    movsd -432(%rbp), %xmm0
    movsd %xmm0, 8(%r11, %rax)
    
    movsd -440(%rbp), %xmm0
    movsd %xmm0, 16(%r11, %rax)
    
    movsd -448(%rbp), %xmm0
    movsd %xmm0, 24(%r11, %rax)
    
    movsd -456(%rbp), %xmm0
    movsd %xmm0, 32(%r11, %rax)
    
    add $1, %r8
    jmp .face_loop
    
.done:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.LC_half:
    .double 0.5
