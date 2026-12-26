.text
.globl ni_faceflux

# Stack layout (local variables):
# rsp+0: tiny
# rsp+8: smalldens
# rsp+16: smallpres
# rsp+24: cvisc
# rsp+32: temporary storage for cell data and computations

ni_faceflux:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 512
    
    mov r12, rdi            # r12 = n
    mov r13, rsi            # r13 = q
    mov r14, rdx            # r14 = shock
    mov r15, rcx            # r15 = hybrid
    mov r8, [rsp+560]       # r8 = flux (8th arg on stack)
    
    # Save float parameters
    movsd [rsp+0], xmm0     # tiny
    movsd [rsp+8], xmm1     # smalldens
    movsd [rsp+16], xmm2    # smallpres
    movsd [rsp+24], xmm3    # cvisc
    
    xor r9, r9              # f = 0 (face counter)
    
.loop_faces:
    cmp r9, r12
    jg .end_faces
    
    # Process face f between cells A=f-1 and B=f
    mov r10, r9
    dec r10                 # r10 = A = f-1
    mov r11, r9             # r11 = B = f
    
    # Helper: offset(i) = 7*(i+3) for cell i in q array
    # We'll compute offsets for cells A-2...A+2 and B-2...B+2
    
    mov rax, r10
    add rax, 1              # A-2 cell index
    add rax, 3
    imul rax, 56            # 7*8 bytes
    mov rbx, rax            # rbx = offset to A-2 data
    
    mov rcx, r11
    add rcx, 1              # B-2 cell index
    add rcx, 3
    imul rcx, 56            # 7*8 bytes
    mov rdx, rcx            # rdx = offset to B-2 data
    
    # Load primitive variables for cells A and B
    # For density (index 0), velocity u (index 1), pressure (index 4), gamma (index 5)
    
    mov rax, r10
    add rax, 3
    imul rax, 56
    movsd xmm10, [r13 + rax]        # rho_A
    movsd xmm11, [r13 + rax + 8]    # u_A
    movsd xmm14, [r13 + rax + 32]   # p_A
    movsd xmm15, [r13 + rax + 40]   # gamma_A
    movsd xmm20, [r13 + rax + 56]   # eps_A
    
    mov rcx, r11
    add rcx, 3
    imul rcx, 56
    movsd xmm12, [r13 + rcx]        # rho_B
    movsd xmm13, [r13 + rcx + 8]    # u_B
    movsd xmm0, [r13 + rcx + 32]    # p_B
    movsd xmm1, [r13 + rcx + 40]    # gamma_B
    movsd xmm21, [r13 + rcx + 56]   # eps_B
    
    # Apply state corrections
    movsd xmm2, [rsp+8]     # smalldens
    movsd xmm3, [rsp+16]    # smallpres
    movsd xmm4, [rsp+0]     # tiny
    
    maxsd xmm10, xmm2       # rho_A
    maxsd xmm12, xmm2       # rho_B
    maxsd xmm14, xmm3       # p_A
    maxsd xmm0, xmm3        # p_B
    
    # Compute sound speeds: c = sqrt(gamma * p / rho)
    movsd xmm5, xmm15
    mulsd xmm5, xmm14
    divsd xmm5, xmm10
    sqrtsd xmm5, xmm5       # c_A
    
    movsd xmm6, xmm1
    mulsd xmm6, xmm0
    divsd xmm6, xmm12
    sqrtsd xmm6, xmm6       # c_B
    
    # Check for vacuum
    movsd xmm7, xmm4        # tiny
    xorpd xmm22, xmm22      # flag = 0
    
    ucomisd xmm10, xmm7
    ja .not_vacuum_a
    movsd xmm22, [rip + .one]
.not_vacuum_a:
    ucomisd xmm12, xmm7
    ja .not_vacuum_b
    movsd xmm22, [rip + .one]
.not_vacuum_b:
    ucomisd xmm14, xmm7
    ja .not_vacuum_p_a
    movsd xmm22, [rip + .one]
.not_vacuum_p_a:
    ucomisd xmm0, xmm7
    ja .not_vacuum_p_b
    movsd xmm22, [rip + .one]
.not_vacuum_p_b:
    
    # Wave speeds
    movsd xmm7, xmm11
    subsd xmm7, xmm5        # u_A - c_A
    movsd xmm8, xmm13
    subsd xmm8, xmm6        # u_B - c_B
    minsd xmm7, xmm8        # S_L = min(...)
    
    movsd xmm8, xmm11
    addsd xmm8, xmm5        # u_A + c_A
    movsd xmm9, xmm13
    addsd xmm9, xmm6        # u_B + c_B
    maxsd xmm8, xmm9        # S_R = max(...)
    
    # Construct conservative variables and fluxes
    # U_L = (rho_A, rho_A*u_A, E_A)
    # U_R = (rho_B, rho_B*u_B, E_B)
    
    movsd [rsp+32], xmm10   # rho_A
    movsd [rsp+40], xmm11   # u_A
    movsd [rsp+48], xmm14   # p_A
    movsd [rsp+56], xmm15   # gamma_A
    movsd [rsp+64], xmm20   # eps_A
    movsd [rsp+72], xmm5    # c_A
    movsd [rsp+80], xmm7    # S_L
    
    movsd [rsp+88], xmm12   # rho_B
    movsd [rsp+96], xmm13   # u_B
    movsd [rsp+104], xmm0   # p_B
    movsd [rsp+112], xmm1   # gamma_B
    movsd [rsp+120], xmm21  # eps_B
    movsd [rsp+128], xmm6   # c_B
    movsd [rsp+136], xmm8   # S_R
    
    # For HLLC, compute intermediate state
    movsd xmm2, xmm10
    mulsd xmm2, xmm11       # rho_A * u_A
    
    movsd xmm3, xmm12
    mulsd xmm3, xmm13       # rho_B * u_B
    
    movsd xmm4, xmm3
    subsd xmm4, xmm2        # rho_B*u_B - rho_A*u_A
    
    movsd xmm5, xmm14
    subsd xmm5, xmm0        # p_A - p_B
    
    movsd xmm6, xmm12
    movsd xmm9, xmm8
    subsd xmm9, xmm13       # S_R - u_B
    mulsd xmm6, xmm9
    
    movsd xmm9, xmm10
    movsd xmm10_copy, xmm7
    movsd xmm10_copy2, xmm11
    mov rax, 1
    cvtsi2sd xmm10_copy, rax
    movsd xmm9copy, xmm7
    subsd xmm9copy, xmm11   # S_L - u_A
    mulsd xmm9copy, xmm10
    
    movsd xmm10, [rsp+32]   # reload rho_A
    subsd xmm6, xmm9copy    # denominator
    
    addsd xmm5, xmm4        # numerator
    
    movsd xmm11_copy, xmm5
    divsd xmm11_copy, xmm6  # q_star
    
    movsd [rsp+144], xmm11_copy   # q_star
    
    # Check S_L >= 0 condition for HLLC
    xorpd xmm30, xmm30
    movsd xmm7, [rsp+80]    # S_L
    ucomisd xmm7, xmm30
    jle .check_s_r
    
    # S_L >= 0: use F_L
    jmp .compute_flux_left
    
.check_s_r:
    movsd xmm8, [rsp+136]   # S_R
    ucomisd xmm8, xmm30
    jge .check_q_star
    
    # S_R < 0: use F_R
    jmp .compute_flux_right
    
.check_q_star:
    movsd xmm11_copy, [rsp+144]  # q_star
    ucomisd xmm11_copy, xmm30
    jl .compute_flux_mid_right
    
    # q_star >= 0: use middle-left
    jmp .compute_flux_mid_left
    
.compute_flux_mid_right:
    # Use F_R
    jmp .compute_flux_right
    
.compute_flux_left:
    movsd xmm10, [rsp+32]   # rho_A
    movsd xmm11, [rsp+40]   # u_A
    movsd xmm14, [rsp+48]   # p_A
    movsd xmm20, [rsp+64]   # eps_A
    
    # Load v_A and w_A
    mov rax, r10
    add rax, 3
    imul rax, 56
    movsd xmm16, [r13 + rax + 16]   # v_A
    movsd xmm17, [r13 + rax + 24]   # w_A
    
    # Flux: F = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u)
    # E = 0.5*rho*(u^2+v^2+w^2) + eps
    
    mov rax, r9
    imul rax, 40            # 5*8 bytes per face
    
    movsd xmm0, xmm10
    mulsd xmm0, xmm11       # rho*u -> flux[0]
    movsd [r8 + rax], xmm0
    
    movsd xmm0, xmm10
    movsd xmm1, xmm11
    mulsd xmm1, xmm11
    mulsd xmm0, xmm1        # rho*u^2
    addsd xmm0, xmm14       # + p
    movsd [r8 + rax + 8], xmm0
    
    movsd xmm0, xmm10
    mulsd xmm0, xmm11
    mulsd xmm0, xmm16       # rho*u*v
    movsd [r8 + rax + 16], xmm0
    
    movsd xmm0, xmm10
    mulsd xmm0, xmm11
    mulsd xmm0, xmm17       # rho*u*w
    movsd [r8 + rax + 24], xmm0
    
    # Energy flux
    movsd xmm0, xmm10
    movsd xmm1, xmm11
    mulsd xmm1, xmm11
    movsd xmm2, xmm16
    mulsd xmm2, xmm16
    addsd xmm1, xmm2
    movsd xmm2, xmm17
    mulsd xmm2, xmm17
    addsd xmm1, xmm2
    movsd xmm2, [rip + .half]
    mulsd xmm0, xmm2
    mulsd xmm0, xmm1
    addsd xmm0, xmm20       # + eps
    addsd xmm0, xmm14       # + p
    mulsd xmm0, xmm11
    movsd [r8 + rax + 32], xmm0
    
    jmp .add_viscosity
    
.compute_flux_right:
    movsd xmm10, [rsp+88]   # rho_B
    movsd xmm11, [rsp+96]   # u_B
    movsd xmm14, [rsp+104]  # p_B
    movsd xmm20, [rsp+120]  # eps_B
    
    mov rax, r11
    add rax, 3
    imul rax, 56
    movsd xmm16, [r13 + rax + 16]   # v_B
    movsd xmm17, [r13 + rax + 24]   # w_B
    
    mov rax, r9
    imul rax, 40
    
    movsd xmm0, xmm10
    mulsd xmm0, xmm11
    movsd [r8 + rax], xmm0
    
    movsd xmm0, xmm10
    movsd xmm1, xmm11
    mulsd xmm1, xmm11
    mulsd xmm0, xmm1
    addsd xmm0, xmm14
    movsd [r8 + rax + 8], xmm0
    
    movsd xmm0, xmm10
    mulsd xmm0, xmm11
    mulsd xmm0, xmm16
    movsd [r8 + rax + 16], xmm0
    
    movsd xmm0, xmm10
    mulsd xmm0, xmm11
    mulsd xmm0, xmm17
    movsd [r8 + rax + 24], xmm0
    
    movsd xmm0, xmm10
    movsd xmm1, xmm11
    mulsd xmm1, xmm11
    movsd xmm2, xmm16
    mulsd xmm2, xmm16
    addsd xmm1, xmm2
    movsd xmm2, xmm17
    mulsd xmm2, xmm17
    addsd xmm1, xmm2
    movsd xmm2, [rip + .half]
    mulsd xmm0, xmm2
    mulsd xmm0, xmm1
    addsd xmm0, xmm20
    addsd xmm0, xmm14
    mulsd xmm0, xmm11
    movsd [r8 + rax + 32], xmm0
    
    jmp .add_viscosity
    
.compute_flux_mid_left:
    # Compute intermediate left flux (simplified)
    mov rax, r9
    imul rax, 40
    movsd xmm0, [r8 + rax]
    jmp .add_viscosity
    
.add_viscosity:
    # Add artificial viscosity if cvisc > 0
    movsd xmm0, [rsp+24]    # cvisc
    xorpd xmm1, xmm1
    ucomisd xmm0, xmm1
    je .next_face
    
    movsd xmm11_a, [rsp+40]    # u_A
    movsd xmm11_b, [rsp+96]    # u_B
    
    subsd xmm11_a, xmm11_b
    maxsd xmm11_a, xmm1
    
    mulsd xmm11_a, xmm0        # nu = cvisc * max(u_A - u_B, 0)
    
    mov rax, r9
    imul rax, 40
    
    # Add viscous correction: F^v += nu * (W_A - W_B)
    movsd xmm10, [rsp+32]   # rho_A
    movsd xmm12, [rsp+88]   # rho_B
    
    movsd xmm0, xmm10
    subsd xmm0, xmm12
    mulsd xmm0, xmm11_a
    addsd xmm0, [r8 + rax]
    movsd [r8 + rax], xmm0
    
.next_face:
    inc r9
    jmp .loop_faces
    
.end_faces:
    add rsp, 512
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.half:      .double 0.5
.one:       .double 1.0
.zero:      .double 0.0
