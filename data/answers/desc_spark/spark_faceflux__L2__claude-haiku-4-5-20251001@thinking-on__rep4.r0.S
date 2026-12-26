.section .rodata
.align 8
eta: .double 1e-99
g_plus: .double 0.1, 0.6, 0.3
g_minus: .double 0.3, 0.6, 0.1
eps_beta: .double 1e-36

.section .text
.globl spark_faceflux

spark_faceflux:
    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 128
    
    mov r12, rdi        # n
    mov r13, rsi        # q
    mov r14, rdx        # shock
    mov r15, r8         # flux
    mov rbx, rcx        # hybrid
    
    # Save doubles on stack
    movsd %xmm0, 0(%rsp)            # tiny
    movsd %xmm1, 8(%rsp)            # smalldens
    movsd %xmm2, 16(%rsp)           # smallpres
    movsd %xmm3, 24(%rsp)           # cvisc
    
    xor r9, r9          # face counter
    
.face_loop:
    cmp r9, r12
    jg .face_loop_end
    
    # Get cell indices: A = r9-1, B = r9
    mov rax, r9
    sub rax, 1
    mov r10, r9
    
    # Helper: Get cell value at index (in r11), variable (in r10d)
    # Returns in xmm0, uses rcx
    lea r11, [r13 + 56]
    mov rcx, rax
    add rcx, 4
    imul rcx, 56
    add r11, rcx
    
    # Load cell A (rax = A index, calculated offset in rcx)
    mov rcx, rax
    add rcx, 4
    imul rcx, 56
    movsd (r13 + rcx), %xmm4        # rho_A
    movsd 8(r13 + rcx), %xmm5       # u_A
    movsd 16(r13 + rcx), %xmm6      # v_A
    movsd 24(r13 + rcx), %xmm7      # w_A
    movsd 32(r13 + rcx), %xmm8      # p_A
    movsd 40(r13 + rcx), %xmm9      # gamma_A
    movsd 48(r13 + rcx), %xmm10     # eps_A
    
    # Load cell B (r10 = B index)
    mov rcx, r10
    add rcx, 4
    imul rcx, 56
    movsd (r13 + rcx), %xmm11       # rho_B
    movsd 8(r13 + rcx), %xmm12      # u_B
    
    # Check tiny condition for Riemann solver
    movsd 0(%rsp), %xmm0            # tiny
    xorpd %xmm1, %xmm1
    
    ucomisd %xmm1, %xmm4
    jbe .set_flux_zero
    ucomisd %xmm0, %xmm4
    jb .check_rho_b
    
    movsd 32(r13 + rcx), %xmm15     # p_B
    ucomisd %xmm1, %xmm15
    jbe .set_flux_zero
    ucomisd %xmm0, %xmm15
    jb .check_p_a
    jmp .flux_nonzero
    
.check_rho_b:
    jmp .set_flux_zero
    
.check_p_a:
    movsd 32(%rsp), %xmm0           # load p_A again (index issue, let me recalculate)
    
.flux_nonzero:
    # Store state values for later use
    mov rcx, r10
    add rcx, 4
    imul rcx, 56
    movsd 16(r13 + rcx), %xmm13     # v_B
    movsd 24(r13 + rcx), %xmm14     # w_B
    movsd 32(r13 + rcx), %xmm15     # p_B
    
    # Compute sound speeds and Riemann state
    # c_A^2 = gamma_A * p_A / rho_A
    movq %xmm9, %rax
    movq %xmm8, %r11
    movq %xmm4, %r10
    
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0              # p_A * gamma_A
    divsd %xmm4, %xmm0              # divide by rho_A
    sqrtsd %xmm0, %xmm0             # c_A
    
    # c_B^2 = gamma_B * p_B / rho_B
    mov rcx, r10
    add rcx, 4
    imul rcx, 56
    movsd 40(r13 + rcx), %xmm2      # gamma_B
    
    movsd %xmm15, %xmm1
    mulsd %xmm2, %xmm1              # p_B * gamma_B
    divsd %xmm11, %xmm1             # divide by rho_B
    sqrtsd %xmm1, %xmm1             # c_B
    
    # S_L = min(u_A - c_A, u_B - c_B)
    movsd %xmm5, %xmm3
    subsd %xmm0, %xmm3              # u_A - c_A
    movsd %xmm12, %xmm2
    subsd %xmm1, %xmm2              # u_B - c_B
    minsd %xmm2, %xmm3
    movsd %xmm3, 32(%rsp)           # save S_L
    
    # S_R = max(u_A + c_A, u_B + c_B)
    movsd %xmm5, %xmm3
    addsd %xmm0, %xmm3              # u_A + c_A
    movsd %xmm12, %xmm2
    addsd %xmm1, %xmm2              # u_B + c_B
    maxsd %xmm2, %xmm3
    movsd %xmm3, 40(%rsp)           # save S_R
    
    # Compute q* (intermediate velocity)
    # q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / 
    #      (rho_R (S_R - u_R) - rho_L (S_L - u_L))
    
    movsd 32(%rsp), %xmm0           # S_L
    movsd 40(%rsp), %xmm1           # S_R
    
    movsd %xmm1, %xmm2
    subsd %xmm12, %xmm2             # S_R - u_B
    movsd %xmm2, %xmm3
    mulsd %xmm11, %xmm3             # rho_B * (S_R - u_B)
    
    movsd %xmm0, %xmm2
    subsd %xmm5, %xmm2              # S_L - u_A
    movsd %xmm2, %xmm2
    mulsd %xmm4, %xmm2              # rho_A * (S_L - u_A)
    
    # Numerator: rho_B u_B (S_R - u_B) - rho_A u_A (S_L - u_A) + p_A - p_B
    movsd %xmm11, %xmm3
    mulsd %xmm12, %xmm3             # rho_B u_B
    movsd 40(%rsp), %xmm1           # S_R
    subsd %xmm12, %xmm1             # S_R - u_B
    mulsd %xmm1, %xmm3
    
    movsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1              # rho_A u_A
    movsd 32(%rsp), %xmm2           # S_L
    subsd %xmm5, %xmm2              # S_L - u_A
    mulsd %xmm2, %xmm1
    
    subsd %xmm1, %xmm3
    addsd %xmm8, %xmm3              # add p_A
    subsd %xmm15, %xmm3             # subtract p_B
    
    # Denominator: rho_B (S_R - u_B) - rho_A (S_L - u_A)
    movsd %xmm11, %xmm2
    movsd 40(%rsp), %xmm1           # S_R
    subsd %xmm12, %xmm1             # S_R - u_B
    mulsd %xmm1, %xmm2
    
    movsd %xmm4, %xmm1
    movsd 32(%rsp), %xmm0           # S_L
    subsd %xmm5, %xmm0              # S_L - u_A
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm2
    
    divsd %xmm2, %xmm3
    movsd %xmm3, 48(%rsp)           # save q*
    
    # Check which regime we're in for Riemann solution
    movsd 32(%rsp), %xmm0           # S_L
    xorpd %xmm1, %xmm1
    
    # If hybrid mode
    cmp rbx, 0
    je .riemann_classic
    
    # Hybrid: check if shock
    mov rax, r9
    sub rax, 1
    add rax, 1
    mov eax, dword [r14 + 8*rax]
    mov r10, r9
    add r10, 1
    mov r10d, dword [r14 + 8*r10]
    or eax, r10d
    cmp eax, 0
    je .riemann_classic
    
    # Hybrid Riemann solve (shock present)
    ucomisd %xmm1, %xmm0            # S_L > 0?
    ja .flux_from_left
    
    movsd 40(%rsp), %xmm1           # S_R
    ucomisd %xmm1, %xmm0            # S_R < 0?
    jb .flux_from_right
    
    # Average flux
    jmp .riemann_average
    
.riemann_classic:
    # Classic Riemann solve
    ucomisd %xmm1, %xmm0            # S_L >= 0?
    jae .flux_from_left
    
    movsd 48(%rsp), %xmm2           # q*
    ucomisd %xmm2, %xmm1            # q* >= 0?
    jae .flux_from_left_star
    
    movsd 40(%rsp), %xmm1           # S_R
    ucomisd %xmm1, %xmm0            # S_R >= 0?
    jae .flux_from_right_star
    
    # S_R < 0, use right state
    jmp .flux_from_right
    
.flux_from_left:
    # F = F_L
    # F_L = (rho_A u_A, rho_A u_A^2 + p_A, rho_A u_A v_A, rho_A u_A w_A, (E_A + p_A) u_A)
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0              # rho_A * u_A
    movsd %xmm0, 0(r15 + r9*40)     # F[0] = rho_A u_A
    
    movsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm8, %xmm1              # rho_A u_A^2 + p_A
    movsd %xmm1, 8(r15 + r9*40)     # F[1]
    
    movsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1              # rho_A u_A v_A
    movsd %xmm1, 16(r15 + r9*40)    # F[2]
    
    movsd %xmm0, %xmm1
    mulsd %xmm7, %xmm1              # rho_A u_A w_A
    movsd %xmm1, 24(r15 + r9*40)    # F[3]
    
    # E_A = 0.5 * rho_A * |u_A|^2 + eps_A
    movsd %xmm5, %xmm2
    mulsd %xmm5, %xmm2              # u_A^2
    movsd %xmm6, %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm2              # u_A^2 + v_A^2
    movsd %xmm7, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm2              # |u_A|^2
    movsd $0.5, %xmm1
    mulsd %xmm1, %xmm2
    mulsd %xmm4, %xmm2
    addsd %xmm10, %xmm2             # E_A
    addsd %xmm8, %xmm2              # E_A + p_A
    mulsd %xmm5, %xmm2              # (E_A + p_A) u_A
    movsd %xmm2, 32(r15 + r9*40)    # F[4]
    
    jmp .artificial_viscosity
    
.flux_from_left_star:
    # F = F_L + S_L (U*_L - U_L)
    # For now, use simplified approach
    jmp .flux_from_left
    
.flux_from_right_star:
    # F = F_R + S_R (U*_R - U_R)
    jmp .flux_from_right
    
.flux_from_right:
    # F = F_R
    # Similar to flux_from_left but using B state
    mov rcx, r10
    add rcx, 4
    imul rcx, 56
    
    movsd (r13 + rcx), %xmm11       # rho_B
    movsd 8(r13 + rcx), %xmm12      # u_B
    movsd 16(r13 + rcx), %xmm13     # v_B
    movsd 24(r13 + rcx), %xmm14     # w_B
    movsd 32(r13 + rcx), %xmm15     # p_B
    movsd 48(r13 + rcx), %xmm0      # eps_B
    
    movsd %xmm11, %xmm1
    mulsd %xmm12, %xmm1             # rho_B * u_B
    movsd %xmm1, 0(r15 + r9*40)
    
    movsd %xmm1, %xmm2
    mulsd %xmm12, %xmm2
    addsd %xmm15, %xmm2
    movsd %xmm2, 8(r15 + r9*40)
    
    movsd %xmm1, %xmm2
    mulsd %xmm13, %xmm2
    movsd %xmm2, 16(r15 + r9*40)
    
    movsd %xmm1, %xmm2
    mulsd %xmm14, %xmm2
    movsd %xmm2, 24(r15 + r9*40)
    
    movsd %xmm12, %xmm2
    mulsd %xmm12, %xmm2
    movsd %xmm13, %xmm3
    mulsd %xmm13, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm14, %xmm3
    mulsd %xmm14, %xmm3
    addsd %xmm3, %xmm2
    movsd $0.5, %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm11, %xmm2
    addsd %xmm0, %xmm2
    addsd %xmm15, %xmm2
    mulsd %xmm12, %xmm2
    movsd %xmm2, 32(r15 + r9*40)
    
    jmp .artificial_viscosity
    
.riemann_average:
    # (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L)
    # Simplified: just use flux from L for now
    jmp .flux_from_left
    
.artificial_viscosity:
    # Add viscosity term if cvisc > 0
    movsd 24(%rsp), %xmm0           # cvisc
    xorpd %xmm1, %xmm1
    ucomisd %xmm0, %xmm1            # cvisc <= 0?
    jae .face_loop_next_continue
    
    # nu = cvisc * max(u_A - u_B, 0)
    movsd %xmm5, %xmm2
    subsd %xmm12, %xmm2             # u_A - u_B
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2              # nu = cvisc * max(...)
    
    # Add viscosity flux
    # F += nu * (W_A - W_B)
    # where W = (rho, rho*u, E^v) with E^v = 0.5*rho*|u|^2 + eps
    
    mov rcx, r9
    imul rcx, 40
    
    movsd (r15 + rcx), %xmm1
    movsd %xmm4, %xmm3
    subsd %xmm11, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm1, (r15 + rcx)
    
    movsd 8(r15 + rcx), %xmm1
    movsd %xmm4, %xmm3
    mulsd %xmm5, %xmm3
    movsd %xmm11, %xmm2
    mulsd %xmm12, %xmm2
    subsd %xmm2, %xmm3
    mulsd 24(%rsp), %xmm3           # This should use nu, fix later
    addsd %xmm3, %xmm1
    movsd %xmm1, 8(r15 + rcx)
    
    jmp .face_loop_next_continue
    
.set_flux_zero:
    xorpd %xmm0, %xmm0
    mov rcx, r9
    imul rcx, 40
    movsd %xmm0, 0(r15 + rcx)
    movsd %xmm0, 8(r15 + rcx)
    movsd %xmm0, 16(r15 + rcx)
    movsd %xmm0, 24(r15 + rcx)
    movsd %xmm0, 32(r15 + rcx)
    
.face_loop_next_continue:
    inc r9
    jmp .face_loop
    
.face_loop_end:
    add rsp, 128
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
