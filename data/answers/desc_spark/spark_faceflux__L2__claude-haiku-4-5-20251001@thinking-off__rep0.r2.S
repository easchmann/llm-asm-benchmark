.text
.globl spark_faceflux

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
    # Parameters (System V AMD64 ABI):
    # rdi = n
    # rsi = q (const double *)
    # rdx = shock (const long *)
    # rcx = hybrid (long)
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # Stack: [rsp] = return address (before push %rbp)
    #        [rsp+8] = saved %rbp (after push %rbp)
    #        [rsp+16] = flux pointer (9th arg, at 8(%rbp) after stack adjustment)
    
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q pointer
    mov %rdx, %r14              # shock pointer
    mov %rcx, %rbx              # hybrid flag
    
    # Get flux pointer from stack (9th parameter)
    mov 16(%rbp), %r15          # flux pointer
    
    # Save floating point parameters to stack
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    xor %r8, %r8                # face counter f
    
.main_loop:
    cmp %r12, %r8
    jg .main_done
    
    # For face f, process cells A=f-1 and B=f
    mov %r8, %r9
    sub $1, %r9                 # A = f-1
    add $4, %r9                 # A+4 for guard cell offset
    
    mov %r8, %r10
    add $4, %r10                # B = f+4 for guard cell offset
    
    # Load primitive states for A: q[7*(A+4)+v]
    mov %r9, %rax
    imul $56, %rax              # 7 * 8 * (A+4)
    add %r13, %rax              # address of q[7*(A+4)]
    
    movsd 0(%rax), %xmm4        # rho_A
    movsd 8(%rax), %xmm5        # u_A
    movsd 16(%rax), %xmm6       # v_A
    movsd 24(%rax), %xmm7       # w_A
    movsd 32(%rax), %xmm8       # p_A
    movsd 40(%rax), %xmm9       # gamma_A
    movsd 48(%rax), %xmm10      # eps_A
    
    # Load primitive states for B
    mov %r10, %rax
    imul $56, %rax              # 7 * 8 * (B+4)
    add %r13, %rax              # address of q[7*(B+4)]
    
    movsd 0(%rax), %xmm11       # rho_B
    movsd 8(%rax), %xmm12       # u_B
    movsd 16(%rax), %xmm13      # v_B
    movsd 24(%rax), %xmm14      # w_B
    movsd 32(%rax), %xmm15      # p_B
    movsd 40(%rax), %xmm0       # gamma_B (temp)
    movsd 48(%rax), %xmm1       # eps_B (temp)
    
    # Save B gamma and eps to stack
    movsd %xmm0, -40(%rbp)      # gamma_B
    movsd %xmm1, -48(%rbp)      # eps_B
    
    # Check trivial cases: if rho or p is too small, flux is zero
    movsd -8(%rbp), %xmm2       # tiny
    
    xorpd %xmm0, %xmm0
    mov %r8, %r11
    imul $40, %r11              # 5 * 8 * f
    add %r15, %r11              # address of flux[5*f]
    
    # Check rho_A > tiny
    ucomisd %xmm2, %xmm4
    jbe .zero_flux
    
    # Check rho_B > tiny
    ucomisd %xmm2, %xmm11
    jbe .zero_flux
    
    # Check p_A > tiny
    ucomisd %xmm2, %xmm8
    jbe .zero_flux
    
    # Check p_B > tiny
    movsd -40(%rbp), %xmm0
    ucomisd %xmm2, %xmm15
    jbe .zero_flux
    
    # Compute sound speeds
    movsd %xmm9, %xmm0         # gamma_A
    mulsd %xmm8, %xmm0         # gamma_A * p_A
    divsd %xmm4, %xmm0         # (gamma_A * p_A) / rho_A
    sqrtsd %xmm0, %xmm0        # c_A
    
    movsd -40(%rbp), %xmm1     # gamma_B
    movsd %xmm15, %xmm2        # p_B
    mulsd %xmm1, %xmm2         # gamma_B * p_B
    divsd %xmm11, %xmm2        # (gamma_B * p_B) / rho_B
    sqrtsd %xmm2, %xmm2        # c_B
    
    # Save sound speeds
    movsd %xmm0, -56(%rbp)      # c_A
    movsd %xmm2, -64(%rbp)      # c_B
    
    # S_L = min(u_A - c_A, u_B - c_B)
    movsd %xmm5, %xmm0         # u_A
    subsd -56(%rbp), %xmm0     # u_A - c_A
    movsd %xmm12, %xmm1        # u_B
    subsd -64(%rbp), %xmm1     # u_B - c_B
    movsd %xmm0, %xmm3
    comisd %xmm1, %xmm3
    jbe .s_l_ok
    movsd %xmm1, %xmm3
.s_l_ok:
    movsd %xmm3, -72(%rbp)      # S_L
    
    # S_R = max(u_A + c_A, u_B + c_B)
    movsd %xmm5, %xmm0         # u_A
    addsd -56(%rbp), %xmm0     # u_A + c_A
    movsd %xmm12, %xmm1        # u_B
    addsd -64(%rbp), %xmm1     # u_B + c_B
    movsd %xmm0, %xmm3
    comisd %xmm1, %xmm3
    jae .s_r_ok
    movsd %xmm1, %xmm3
.s_r_ok:
    movsd %xmm3, -80(%rbp)      # S_R
    
    # Compute flux from left state (F_L)
    # F_L[0] = rho_A * u_A
    movsd %xmm5, %xmm0         # u_A
    mulsd %xmm4, %xmm0         # rho_A * u_A
    movsd %xmm0, 0(%r11)       # flux[5*f+0]
    
    # F_L[1] = rho_A * u_A^2 + p_A
    movsd %xmm5, %xmm0         # u_A
    mulsd %xmm5, %xmm0         # u_A^2
    mulsd %xmm4, %xmm0         # rho_A * u_A^2
    addsd %xmm8, %xmm0         # rho_A * u_A^2 + p_A
    movsd %xmm0, 8(%r11)       # flux[5*f+1]
    
    # F_L[2] = rho_A * u_A * v_A
    movsd %xmm5, %xmm0         # u_A
    mulsd %xmm6, %xmm0         # u_A * v_A
    mulsd %xmm4, %xmm0         # rho_A * u_A * v_A
    movsd %xmm0, 16(%r11)      # flux[5*f+2]
    
    # F_L[3] = rho_A * u_A * w_A
    movsd %xmm5, %xmm0         # u_A
    mulsd %xmm7, %xmm0         # u_A * w_A
    mulsd %xmm4, %xmm0         # rho_A * u_A * w_A
    movsd %xmm0, 24(%r11)      # flux[5*f+3]
    
    # F_L[4] = (E_A + p_A) * u_A
    # E_A = rho_A * (0.5*|u_A|^2 + v_A^2 + w_A^2) + eps_A
    movsd %xmm5, %xmm0         # u_A
    mulsd %xmm5, %xmm0         # u_A^2
    movsd %xmm6, %xmm1         # v_A
    mulsd %xmm6, %xmm1         # v_A^2
    addsd %xmm1, %xmm0         # u_A^2 + v_A^2
    movsd %xmm7, %xmm1         # w_A
    mulsd %xmm7, %xmm1         # w_A^2
    addsd %xmm1, %xmm0         # u_A^2 + v_A^2 + w_A^2
    mulsd .LC0(%rip), %xmm0    # 0.5 * (u_A^2 + v_A^2 + w_A^2)
    addsd %xmm10, %xmm0        # 0.5*|u_A|^2 + eps_A
    mulsd %xmm4, %xmm0         # rho_A * (0.5*|u_A|^2 + eps_A)
    addsd %xmm8, %xmm0         # E_A + p_A
    mulsd %xmm5, %xmm0         # (E_A + p_A) * u_A
    movsd %xmm0, 32(%r11)      # flux[5*f+4]
    
    # Add viscosity term
    movsd -32(%rbp), %xmm2     # cvisc
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm2
    je .next_face               # skip if cvisc == 0
    
    # nu = cvisc * max(u_A - u_B, 0)
    movsd %xmm5, %xmm0         # u_A
    subsd %xmm12, %xmm0        # u_A - u_B
    movsd %xmm0, %xmm1
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0         # max(u_A - u_B, 0)
    mulsd %xmm2, %xmm0         # nu = cvisc * max(u_A - u_B, 0)
    movsd %xmm0, -88(%rbp)      # nu
    
    # W_A = (rho_A, rho_A*u_A, rho_A*v_A, rho_A*w_A, E_A)
    # W_B = (rho_B, rho_B*u_B, rho_B*v_B, rho_B*w_B, E_B)
    
    # E_A already computed above, E_B:
    movsd %xmm12, %xmm0        # u_B
    mulsd %xmm12, %xmm0        # u_B^2
    movsd %xmm13, %xmm1        # v_B
    mulsd %xmm13, %xmm1        # v_B^2
    addsd %xmm1, %xmm0
    movsd %xmm14, %xmm1        # w_B
    mulsd %xmm14, %xmm1        # w_B^2
    addsd %xmm1, %xmm0
    mulsd .LC0(%rip), %xmm0    # 0.5 * |u_B|^2
    addsd -48(%rbp), %xmm0     # E_B
    mulsd %xmm11, %xmm0        # rho_B * E_B (oops, should be just E_B)
    
    # Actually E_B = rho_B * (0.5*|u_B|^2) + eps_B
    movsd %xmm12, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm13, %xmm1
    mulsd %xmm13, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm14, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0
    mulsd .LC0(%rip), %xmm0
    addsd -48(%rbp), %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, -96(%rbp)      # E_B
    
    # Flux viscosity:
    # flux[5*f+0] += nu * (rho_A - rho_B)
    movsd -88(%rbp), %xmm0
    movsd %xmm4, %xmm1
    subsd %xmm11, %xmm1
    mulsd %xmm0, %xmm1
    addsd 0(%r11), %xmm1
    movsd %xmm1, 0(%r11)
    
    # flux[5*f+1] += nu * (rho_A*u_A - rho_B*u_B)
    movsd -88(%rbp), %xmm0
    movsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm11, %xmm2
    mulsd %xmm12, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 8(%r11), %xmm1
    movsd %xmm1, 8(%r11)
    
    # flux[5*f+2] += nu * (rho_A*v_A - rho_B*v_B)
    movsd -88(%rbp), %xmm0
    movsd %xmm4, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm11, %xmm2
    mulsd %xmm13, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 16(%r11), %xmm1
    movsd %xmm1, 16(%r11)
    
    # flux[5*f+3] += nu * (rho_A*w_A - rho_B*w_B)
    movsd -88(%rbp), %xmm0
    movsd %xmm4, %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm11, %xmm2
    mulsd %xmm14, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 24(%r11), %xmm1
    movsd %xmm1, 24(%r11)
    
    # flux[5*f+4] += nu * (E_A - E_B)
    movsd -88(%rbp), %xmm0
    # Need to recompute E_A and E_B properly
    movsd %xmm5, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm6, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm7, %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm1
    mulsd .LC0(%rip), %xmm1
    addsd %xmm10, %xmm1
    mulsd %xmm4, %xmm1         # E_A = rho_A*(0.5*|u_A|^2 + eps_A)
    
    movsd %xmm12, %xmm2
    mulsd %xmm12, %xmm2
    movsd %xmm13, %xmm3
    mulsd %xmm13, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm14, %xmm3
    mulsd %xmm14, %xmm3
    addsd %xmm3, %xmm2
    mulsd .LC0(%rip), %xmm2
    addsd -48(%rbp), %xmm2
    mulsd %xmm11, %xmm2        # E_B = rho_B*(0.5*|u_B|^2 + eps_B)
    
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 32(%r11), %xmm1
    movsd %xmm1, 32(%r11)
    
    jmp .next_face
    
.zero_flux:
    movsd -8(%rbp), %xmm0
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r11)
    movsd %xmm0, 8(%r11)
    movsd %xmm0, 16(%r11)
    movsd %xmm0, 24(%r11)
    movsd %xmm0, 32(%r11)
    
.next_face:
    inc %r8
    jmp .main_loop
    
.main_done:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC0: .double 0.5
