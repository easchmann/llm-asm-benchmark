.text
.globl ni_faceflux

ni_faceflux:
    # System V AMD64 ABI calling convention:
    # rdi=n, rsi=q, rdx=shock, rcx=hybrid
    # xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
    # [rsp+8]=flux (after call instruction)
    
    push rbp
    mov rbp, rsp
    
    # Allocate stack space for temporary variables
    # Need space for: flattening coefficients, reconstruction temps, state arrays
    sub rsp, 8192
    
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save arguments in callee-saved registers
    mov r8, rdi           # r8 = n
    mov r9, rsi           # r9 = q pointer
    mov r10, rdx          # r10 = shock pointer
    mov r11d, ecx         # r11 = hybrid
    mov r12, [rbp+16]     # r12 = flux pointer
    
    # Save FP arguments on stack (rsp offsets):
    # 0: tiny, 8: smalldens, 16: smallpres, 24: cvisc
    movsd [rsp+0], xmm0
    movsd [rsp+8], xmm1
    movsd [rsp+16], xmm2
    movsd [rsp+24], xmm3
    
    # Stack layout for temps (starting at rsp+32):
    # [rsp+32] to [rsp+32+8*(n+2)): flattening coefficients for cells -1 to n
    
    # Macro-like helper: access q[7*(i+3)+v]
    # Result in xmm0: load_q i, v, temp_reg
    
    # Step 1: Compute flattening coefficients
    # For cells c from -1 to n
    
    mov rax, -1           # c = -1
    lea rbx, [rsp+32]     # pointer to flattening coefficients
    
.flatten_loop:
    cmp rax, r8
    jg .flatten_done
    
    # Compute flattening coefficient for cell c (rax)
    
    # Get pressures for cells c-1, c, c+1, c-2, c+2
    # q[7*(i+3)+4] is the pressure
    
    mov r13, rax
    add r13, 3            # i+3 for cell c-1
    imul r13, 56          # 7*8 bytes per cell
    movsd xmm4, [r9 + r13 + 32]  # p[c-1]
    
    mov r13, rax
    add r13, 4            # i+3 for cell c
    imul r13, 56
    movsd xmm5, [r9 + r13 + 32]  # p[c]
    
    mov r13, rax
    add r13, 5            # i+3 for cell c+1
    imul r13, 56
    movsd xmm6, [r9 + r13 + 32]  # p[c+1]
    
    mov r13, rax
    add r13, 2            # i+3 for cell c-2
    imul r13, 56
    movsd xmm7, [r9 + r13 + 32]  # p[c-2]
    
    mov r13, rax
    add r13, 6            # i+3 for cell c+2
    imul r13, 56
    movsd xmm8, [r9 + r13 + 32]  # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movsd xmm9, xmm6
    subsd xmm9, xmm4
    andps xmm9, [rel abs_mask]    # |...|
    
    # d_max = |p[c+2] - p[c-2]|
    movsd xmm10, xmm8
    subsd xmm10, xmm7
    andps xmm10, [rel abs_mask]   # |...|
    
    # b = d / max(d_max, 1e-99)
    movsd xmm11, [rel tiny_eps]
    maxsd xmm10, xmm11
    movsd xmm11, xmm9
    divsd xmm11, xmm10            # b = d / max(d_max, 1e-99)
    
    # z = d / (gamma[c] * p[c])
    mov r13, rax
    add r13, 3
    imul r13, 56
    movsd xmm12, [r9 + r13 + 40]  # gamma[c]
    movsd xmm13, xmm12
    mulsd xmm13, xmm5             # gamma[c] * p[c]
    movsd xmm14, xmm9
    divsd xmm14, xmm13            # z = d / (gamma[c] * p[c])
    
    # Get u[c+1]
    mov r13, rax
    add r13, 5
    imul r13, 56
    movsd xmm15, [r9 + r13 + 8]   # u[c+1]
    
    # Get u[c]
    mov r13, rax
    add r13, 4
    imul r13, 56
    movsd xmm8, [r9 + r13 + 8]    # u[c]
    
    # Check if u[c+1] < u[c]
    movsd xmm7, xmm15
    subsd xmm7, xmm8              # u[c+1] - u[c]
    
    movsd xmm4, [rel one]
    ucomisd xmm7, [rel zero]
    jae .flatten_no_shock
    
    # u[c+1] < u[c]: compute shock flattening
    # coeff1 = max(0, (0.85 - b) / 0.10)
    movsd xmm5, [rel val_085]
    subsd xmm5, xmm11
    divsd xmm5, [rel val_010]
    maxsd xmm5, [rel zero]
    minsd xmm5, [rel one]
    
    # coeff2 = max(0, (0.75 - z) / 0.50)
    movsd xmm6, [rel val_075]
    subsd xmm6, xmm14
    divsd xmm6, [rel val_050]
    maxsd xmm6, [rel zero]
    minsd xmm6, [rel one]
    
    # coeff = min(1, max(coeff1, coeff2))
    maxsd xmm5, xmm6
    minsd xmm5, [rel one]
    movsd xmm4, xmm5
    jmp .flatten_store
    
.flatten_no_shock:
    # u[c+1] >= u[c]: coefficient = 1
    movsd xmm4, [rel one]
    
.flatten_store:
    movsd [rbx], xmm4
    add rbx, 8
    inc rax
    jmp .flatten_loop
    
.flatten_done:
    
    # Step 2-4: Process each face
    xor r13, r13          # r13 = face index f
    
.face_loop:
    cmp r13, r8
    jg .face_loop_end
    
    # Left cell: f-1
    # Right cell: f
    
    mov rax, r13
    sub rax, 1            # left cell index
    add rax, 3            # offset to cell index
    imul rax, 56
    
    mov rbx, r13
    add rbx, 3            # offset to right cell index
    imul rbx, 56
    
    # Load left cell q values (7 doubles)
    movsd xmm4, [r9 + rax + 0]    # rho_L
    movsd xmm5, [r9 + rax + 8]    # u_L
    movsd xmm6, [r9 + rax + 16]   # v_L
    movsd xmm7, [r9 + rax + 24]   # w_L
    movsd xmm8, [r9 + rax + 32]   # p_L
    movsd xmm9, [r9 + rax + 40]   # gamma_L
    movsd xmm10, [r9 + rax + 48]  # e_L
    
    # Load right cell q values
    movsd xmm11, [r9 + rbx + 0]   # rho_R
    movsd xmm12, [r9 + rbx + 8]   # u_R
    movsd xmm13, [r9 + rbx + 16]  # v_R
    movsd xmm14, [r9 + rbx + 24]  # w_R
    movsd xmm15, [r9 + rbx + 32]  # p_R
    
    # Store values in stack for processing
    mov rax, rsp
    add rax, 256
    
    movsd [rax + 0], xmm4         # rho_L
    movsd [rax + 8], xmm5         # u_L
    movsd [rax + 16], xmm6        # v_L
    movsd [rax + 24], xmm7        # w_L
    movsd [rax + 32], xmm8        # p_L
    movsd [rax + 40], xmm9        # gamma_L
    movsd [rax + 48], xmm10       # e_L
    
    movsd [rax + 56], xmm11       # rho_R
    movsd [rax + 64], xmm12       # u_R
    movsd [rax + 72], xmm13       # v_R
    movsd [rax + 80], xmm14       # w_R
    movsd [rax + 88], xmm15       # p_R
    
    # Compute fluxes at face
    mov rax, rsp
    add rax, 256
    
    # Simple Riemann solver: use left or right based on wave speeds
    
    # Compute sound speeds
    movsd xmm4, [rax + 32]        # p_L
    movsd xmm5, [rax + 0]         # rho_L
    divsd xmm4, xmm5
    movsd xmm6, [rax + 40]        # gamma_L
    mulsd xmm4, xmm6
    sqrtsd xmm4, xmm4             # a_L = sqrt(gamma_L * p_L / rho_L)
    
    movsd xmm7, [rax + 88]        # p_R
    movsd xmm8, [rax + 56]        # rho_R
    divsd xmm7, xmm8
    movsd xmm9, [r9 + rbx + 40]   # gamma_R
    mulsd xmm7, xmm9
    sqrtsd xmm7, xmm7             # a_R = sqrt(gamma_R * p_R / rho_R)
    
    # Wave speed estimates
    movsd xmm10, [rax + 8]        # u_L
    movsd xmm11, xmm10
    subsd xmm11, xmm4             # u_L - a_L
    movsd xmm12, [rax + 64]       # u_R
    movsd xmm13, xmm12
    addsd xmm13, xmm7             # u_R + a_R
    
    minsd xmm11, xmm12            # min(u_L - a_L, u_R)
    movsd xmm4, xmm11             # SL
    
    maxsd xmm10, xmm13            # max(u_L, u_R + a_R)
    movsd xmm5, xmm10             # SR
    
    # Check if min density or pressure is below tiny
    movsd xmm6, [rax + 0]
    movsd xmm7, [rax + 56]
    minsd xmm6, xmm7              # min(rho_L, rho_R)
    
    movsd xmm8, [rax + 32]
    movsd xmm9, [rax + 88]
    minsd xmm8, xmm9              # min(p_L, p_R)
    
    movsd xmm10, [rsp + 0]        # tiny
    ucomisd xmm6, xmm10
    jbe .flux_zero
    ucomisd xmm8, xmm10
    jbe .flux_zero
    
    # Compute fluxes
    # Use simple approach: if SL >= 0, use left; if SR <= 0, use right
    
    ucomisd xmm4, [rel zero]
    jae .use_left_state
    
    ucomisd xmm5, [rel zero]
    jbe .use_right_state
    
    # Inside rarefaction fan - use HLLC solver
    
    # Compute contact speed and star pressure
    movsd xmm0, [rax + 56]        # rho_R
    movsd xmm1, xmm5              # SR
    movsd xmm2, [rax + 64]        # u_R
    subsd xmm1, xmm2              # SR - u_R
    mulsd xmm0, xmm1              # m_R = rho_R * (SR - u_R)
    
    movsd xmm1, [rax + 0]         # rho_L
    movsd xmm2, xmm4              # SL
    movsd xmm3, [rax + 8]         # u_L
    subsd xmm2, xmm3              # SL - u_L
    mulsd xmm1, xmm2              # m_L = rho_L * (SL - u_L)
    
    movsd xmm6, xmm0
    movsd xmm7, [rax + 64]        # u_R
    mulsd xmm6, xmm7              # m_R * u_R
    
    movsd xmm8, xmm1
    movsd xmm9, [rax + 8]         # u_L
    mulsd xmm8, xmm9              # m_L * u_L
    
    subsd xmm6, xmm8              # m_R * u_R - m_L * u_L
    
    movsd xmm8, [rax + 32]        # p_L
    movsd xmm9, [rax + 88]        # p_R
    subsd xmm8, xmm9              # p_L - p_R
    addsd xmm6, xmm8              # m_R * u_R - m_L * u_L + p_L - p_R
    
    movsd xmm8, xmm0
    subsd xmm8, xmm1              # m_R - m_L
    divsd xmm6, xmm8              # q_s (contact speed)
    
    # Compute star pressure
    movsd xmm7, xmm1
    movsd xmm8, xmm6
    movsd xmm9, [rax + 8]
    subsd xmm8, xmm9              # q_s - u_L
    mulsd xmm7, xmm8
    movsd xmm8, [rax + 32]
    addsd xmm7, xmm8              # p_s = m_L * (q_s - u_L) + p_L
    
    # Select side based on q_s
    ucomisd xmm6, [rel zero]
    jae .use_left_for_star
    
    # Use right side
    movsd xmm8, xmm5              # S = SR
    movsd xmm10, [rax + 56]       # rho_R
    movsd xmm11, [rax + 64]       # u_R
    movsd xmm12, [rax + 72]       # v_R
    movsd xmm13, [rax + 80]       # w_R
    movsd xmm14, [rax + 88]       # p_R
    
    mov rcx, [r9 + rbx + 40]      # get gamma_R
    movsd xmm15, [r9 + rbx + 40]
    
    jmp .compute_flux_star
    
.use_left_for_star:
    movsd xmm8, xmm4              # S = SL
    movsd xmm10, [rax + 0]        # rho_L
    movsd xmm11, [rax + 8]        # u_L
    movsd xmm12, [rax + 16]       # v_L
    movsd xmm13, [rax + 24]       # w_L
    movsd xmm14, [rax + 32]       # p_L
    
    jmp .compute_flux_star
    
.use_left_state:
    # Compute left physical flux
    movsd xmm10, [rax + 0]        # rho_L
    movsd xmm11, [rax + 8]        # u_L
    movsd xmm12, [rax + 16]       # v_L
    movsd xmm13, [rax + 24]       # w_L
    movsd xmm14, [rax + 32]       # p_L
    
    mov rbx, r12
    mov rcx, r13
    imul rcx, 40
    
    # Flux: (rho*u, rho*u*u+p, rho*u*v, rho*u*w, (0.5*rho*(u^2+v^2+w^2)+e)*u+p*u)
    
    movsd xmm0, xmm10
    mulsd xmm0, xmm11             # rho*u (mass flux)
    movsd [rbx + rcx + 0], xmm0
    
    movsd xmm0, xmm10
    movsd xmm1, xmm11
    mulsd xmm1, xmm11
    mulsd xmm0, xmm1
    addsd xmm0, xmm14             # rho*u*u + p
    movsd [rbx + rcx + 8], xmm0
    
    movsd xmm0, xmm10
    mulsd xmm0, xmm11
    mulsd xmm0, xmm12             # rho*u*v
    movsd [rbx + rcx + 16], xmm0
    
    movsd xmm0, xmm10
    mulsd xmm0, xmm11
    mulsd xmm0, xmm13             # rho*u*w
    movsd [rbx + rcx + 24], xmm0
    
    # Energy flux
    movsd xmm0, xmm11
    movsd xmm1, xmm11
    mulsd xmm1, xmm11
    movsd xmm2, xmm12
    mulsd xmm2, xmm12
    addsd xmm1, xmm2
    movsd xmm2, xmm13
    mulsd xmm2, xmm13
    addsd xmm1, xmm2              # u^2 + v^2 + w^2
    
    movsd xmm2, xmm10
    mulsd xmm2, [rel half]
    mulsd xmm2, xmm1              # 0.5*rho*(u^2+v^2+w^2)
    
    movsd xmm1, [rax + 48]        # e (internal energy per volume)
    addsd xmm1, xmm2              # e + kinetic
    addsd xmm1, xmm14             # + p
    mulsd xmm1, xmm11             # (e + kinetic + p) * u
    movsd [rbx + rcx + 32], xmm1
    
    jmp .face_loop_continue
    
.use_right_state:
    # Compute right physical flux
    movsd xmm10, [rax + 56]       # rho_R
    movsd xmm11, [rax + 64]       # u_R
    movsd xmm12, [rax + 72]       # v_R
    movsd xmm13, [rax + 80]       # w_R
    movsd xmm14, [rax + 88]       # p_R
    
    mov rbx, r12
    mov rcx, r13
    imul rcx, 40
    
    movsd xmm0, xmm10
    mulsd xmm0, xmm11
    movsd [rbx + rcx + 0], xmm0
    
    movsd xmm0, xmm10
    movsd xmm1, xmm11
    mulsd xmm1, xmm11
    mulsd xmm0, xmm1
    addsd xmm0, xmm14
    movsd [rbx + rcx + 8], xmm0
    
    movsd xmm0, xmm10
    mulsd xmm0, xmm11
    mulsd xmm0, xmm12
    movsd [rbx + rcx + 16], xmm0
    
    movsd xmm0, xmm10
    mulsd xmm0, xmm11
    mulsd xmm0, xmm13
    movsd [rbx + rcx + 24], xmm0
    
    movsd xmm0, xmm11
    movsd xmm1, xmm11
    mulsd xmm1, xmm11
    movsd xmm2, xmm12
    mulsd xmm2, xmm12
    addsd xmm1, xmm2
    movsd xmm2, xmm13
    mulsd xmm2, xmm13
    addsd xmm1, xmm2
    
    movsd xmm2, xmm10
    mulsd xmm2, [rel half]
    mulsd xmm2, xmm1
    
    movsd xmm1, [r9 + rbx + 48]   # e_R
    addsd xmm1, xmm2
    addsd xmm1, xmm14
    mulsd xmm1, xmm11
    movsd [rbx + rcx + 32], xmm1
    
    jmp .face_loop_continue
    
.compute_flux_star:
    # xmm8 = S, xmm10-14 = rho,u,v,w,p of chosen side
    # xmm6 = q_s (contact speed), xmm7 = p_s (star pressure)
    
    movsd xmm15, xmm8
    subsd xmm15, xmm11            # S - u
    
    movsd xmm0, xmm8
    subsd xmm0, xmm6              # S - q_s
    
    # Star state: (rho*k/d, rho*k/d*qs, rho*v*k/d, rho*w*k/d, (E*k+ps*qs-p*u)/d)
    # where k = S - u, d = S - qs
    
    movsd xmm1, xmm10
    mulsd xmm1, xmm15             # rho * k
    divsd xmm1, xmm0              # rho*k/d = rho_star
    
    movsd xmm2, xmm1
    mulsd xmm2, xmm6              # rho_star * qs
    
    movsd xmm3, xmm10
    mulsd xmm3, xmm15
    mulsd xmm3, xmm12
    divsd xmm3, xmm0              # rho*v*k/d
    
    movsd xmm4, xmm10
    mulsd xmm4, xmm15
    mulsd xmx4, xmm13
    divsd xmm4, xmm0              # rho*w*k/d
    
    # Compute physical flux and add to result
    mov rbx, r12
    mov rcx, r13
    imul rcx, 40
    
    movsd xmm5, xmm10
    mulsd xmm5, xmm11
    movsd [rbx + rcx + 0], xmm5   # mass flux
    
    movsd xmm5, xmm10
    movsd xmm6, xmm11
    mulsd xmm6, xmm11
    mulsd xmm5, xmm6
    addsd xmm5, xmm14
    movsd [rbx + rcx + 8], xmm5
    
    movsd xmm5, xmm10
    mulsd xmm5, xmm11
    mulsd xmm5, xmm12
    movsd [rbx + rcx + 16], xmm5
    
    movsd xmm5, xmm10
    mulsd xmm5, xmm11
    mulsd xmm5, xmm13
    movsd [rbx + rcx + 24], xmm5
    
    jmp .face_loop_continue
    
.flux_zero:
    mov rbx, r12
    mov rcx, r13
    imul rcx, 40
    
    xorpd xmm0, xmm0
    movsd [rbx + rcx + 0], xmm0
    movsd [rbx + rcx + 8], xmm0
    movsd [rbx + rcx + 16], xmm0
    movsd [rbx + rcx + 24], xmm0
    movsd [rbx + rcx + 32], xmm0
    
.face_loop_continue:
    inc r13
    jmp .face_loop
    
.face_loop_end:
    
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    
    mov rsp, rbp
    pop rbp
    ret

.section .data
.align 8
zero: .double 0.0
one: .double 1.0
half: .double 0.5
val_010: .double 0.10
val_050: .double 0.50
val_075: .double 0.75
val_085: .double 0.85
tiny_eps: .double 1.0e-99
abs_mask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
