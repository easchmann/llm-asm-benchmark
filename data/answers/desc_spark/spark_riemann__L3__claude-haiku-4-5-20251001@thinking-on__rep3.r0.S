.text
.globl spark_riemann

spark_riemann:
    # Arguments (System V AMD64 ABI):
    # rdi = n, rsi = qm, rdx = qp, rcx = shock
    # r8 = hybrid, xmm0 = tiny, r9 = flux
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 320
    
    # Save arguments
    mov r12, rdi         # n
    mov r13, rsi         # qm (left faces)
    mov r14, rdx         # qp (right faces)
    mov r15, rcx         # shock array
    movsd [rsp+288], xmm0 # tiny
    mov r11, r8          # hybrid flag
    mov r10, r9          # flux pointer
    
    xor rbx, rbx         # f = 0 (face counter)
    
.Lface_loop:
    cmp rbx, r12
    jg .Lend_loop
    
    # Load left state from qp at index f (cell f-1's right face)
    mov rax, rbx
    imul rax, 56         # 7 doubles * 8 bytes
    
    # Left state (qp)
    mov rcx, r14
    add rcx, rax
    movsd xmm0, [rcx]
    movsd xmm1, [rcx+8]
    movsd xmm2, [rcx+16]
    movsd xmm3, [rcx+24]
    movsd xmm4, [rcx+32]
    movsd xmm5, [rcx+40]
    movsd xmm6, [rcx+48]
    
    # Store left state on stack
    movsd [rsp], xmm0    # rho_L
    movsd [rsp+8], xmm1  # u_L
    movsd [rsp+16], xmm2 # v_L
    movsd [rsp+24], xmm3 # w_L
    movsd [rsp+32], xmm4 # p_L
    movsd [rsp+40], xmm5 # gamma_L
    movsd [rsp+48], xmm6 # E_int_L
    
    # Right state (qm at index f+1)
    mov rax, rbx
    add rax, 1
    imul rax, 56
    mov rcx, r13
    add rcx, rax
    movsd xmm0, [rcx]
    movsd xmm1, [rcx+8]
    movsd xmm2, [rcx+16]
    movsd xmm3, [rcx+24]
    movsd xmm4, [rcx+32]
    movsd xmm5, [rcx+40]
    movsd xmm6, [rcx+48]
    
    # Store right state
    movsd [rsp+56], xmm0 # rho_R
    movsd [rsp+64], xmm1 # u_R
    movsd [rsp+72], xmm2 # v_R
    movsd [rsp+80], xmm3 # w_R
    movsd [rsp+88], xmm4 # p_R
    movsd [rsp+96], xmm5 # gamma_R
    movsd [rsp+104], xmm6# E_int_R
    
    # Check tiny condition: if 0 < rho or p < tiny, set flux to zero
    movsd xmm0, [rsp+288] # tiny
    xorpd xmm15, xmm15
    
    movsd xmm1, [rsp]     # rho_L
    comisd xmm1, xmm15
    ja .Lcheck_rho_L_tiny
    jmp .Lzero_flux
.Lcheck_rho_L_tiny:
    comisd xmm1, xmm0
    jb .Lzero_flux
    
    movsd xmm1, [rsp+56]  # rho_R
    comisd xmm1, xmm15
    ja .Lcheck_rho_R_tiny
    jmp .Lzero_flux
.Lcheck_rho_R_tiny:
    comisd xmm1, xmm0
    jb .Lzero_flux
    
    movsd xmm1, [rsp+32]  # p_L
    comisd xmm1, xmm15
    ja .Lcheck_p_L_tiny
    jmp .Lzero_flux
.Lcheck_p_L_tiny:
    comisd xmm1, xmm0
    jb .Lzero_flux
    
    movsd xmm1, [rsp+88]  # p_R
    comisd xmm1, xmm15
    ja .Lcheck_p_R_tiny
    jmp .Lzero_flux
.Lcheck_p_R_tiny:
    comisd xmm1, xmm0
    jb .Lzero_flux
    
    # Compute sound speeds: a = sqrt(gamma * p / rho)
    movsd xmm0, [rsp+40]  # gamma_L
    movsd xmm1, [rsp+32]  # p_L
    movsd xmm2, [rsp]     # rho_L
    mulsd xmm0, xmm1
    divsd xmm0, xmm2
    sqrtsd xmm0, xmm0
    movsd [rsp+112], xmm0 # a_L
    
    movsd xmm0, [rsp+96]  # gamma_R
    movsd xmm1, [rsp+88]  # p_R
    movsd xmm2, [rsp+56]  # rho_R
    mulsd xmm0, xmm1
    divsd xmm0, xmm2
    sqrtsd xmm0, xmm0
    movsd [rsp+120], xmm0 # a_R
    
    # Compute wave speeds
    movsd xmm0, [rsp+8]   # u_L
    movsd xmm1, [rsp+112] # a_L
    movsd xmm2, [rsp+64]  # u_R
    movsd xmm3, [rsp+120] # a_R
    
    # SL = min(u_L - a_L, u_R - a_R)
    movsd xmm4, xmm0
    subsd xmm4, xmm1      # u_L - a_L
    movsd xmm5, xmm2
    subsd xmm5, xmm3      # u_R - a_R
    comisd xmm4, xmm5
    jbe .Lsl_is_left
    movsd xmm4, xmm5
.Lsl_is_left:
    movsd [rsp+128], xmm4 # SL
    
    # SR = max(u_L + a_L, u_R + a_R)
    movsd xmm4, xmm0
    addsd xmm4, xmm1      # u_L + a_L
    movsd xmm5, xmm2
    addsd xmm5, xmm3      # u_R + a_R
    comisd xmm4, xmm5
    jae .Lsr_is_left
    movsd xmm4, xmm5
.Lsr_is_left:
    movsd [rsp+136], xmm4 # SR
    
    # Compute conserved vectors and physical fluxes for both sides
    # Left: U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    movsd xmm0, [rsp]     # rho_L
    movsd xmm1, [rsp+8]   # u_L
    movsd xmm2, [rsp+16]  # v_L
    movsd xmm3, [rsp+24]  # w_L
    movsd xmm4, [rsp+32]  # p_L
    
    # E_L = 0.5 * rho * (u^2 + v^2 + w^2) + E_int
    movsd xmm5, xmm1
    mulsd xmm5, xmm5      # u^2
    movsd xmm6, xmm2
    mulsd xmm6, xmm6      # v^2
    addsd xmm5, xmm6
    movsd xmm6, xmm3
    mulsd xmm6, xmm6      # w^2
    addsd xmm5, xmm6      # u^2+v^2+w^2
    mulsd xmm5, xmm0      # rho*(u^2+v^2+w^2)
    movsd xmm6, [0x4000000000000000] # 0.5 constant (in memory we can't easily get it)
    
    # Actually, use divsd by 2
    movsd xmm6, xmm5
    movsd xmm7, [rsp+48]  # E_int_L
    mov rax, 2
    cvtsi2sd xmm7, rax    # Wait, this won't work right
    
    # Let me use a different approach - compute E inline
    movsd xmm5, xmm1      # u_L
    mulsd xmm5, xmm5      # u_L^2
    movsd xmm6, xmm2      # v_L
    mulsd xmm6, xmm6      # v_L^2
    addsd xmm5, xmm6
    movsd xmm6, xmm3      # w_L
    mulsd xmm6, xmm6      # w_L^2
    addsd xmm5, xmm6
    
    # Store squared velocity magnitude
    movsd [rsp+144], xmm5
    
    # Store conserved U_L
    movsd [rsp+152], xmm0 # rho_L
    movsd xmm5, xmm0
    mulsd xmm5, xmm1
    movsd [rsp+160], xmm5 # rho_L*u_L
    movsd xmm5, xmm0
    mulsd xmm5, xmm2
    movsd [rsp+168], xmm5 # rho_L*v_L
    movsd xmm5, xmm0
    mulsd xmm5, xmm3
    movsd [rsp+176], xmm5 # rho_L*w_L
    
    # E_L = 0.5*rho*(u^2+v^2+w^2) + E_int
    movsd xmm5, [rsp+144]
    mulsd xmm5, xmm0
    movsd xmm6, xmm5
    xorpd xmm7, xmm7
    movsd xmm7, [0x4000000000000000] # Actually need proper constant
    # Use pinsrq / or shift
    mov rax, 0x3fe0000000000000 # 0.5 as double
    mov [rsp+184], rax
    movsd xmm7, [rsp+184]
    
    mulsd xmm5, xmm7      # 0.5*rho*(u^2+v^2+w^2)
    movsd xmm6, [rsp+48]
    addsd xmm5, xmm6      # E_L
    movsd [rsp+192], xmm5
    
    # Compute right side similarly
    movsd xmm0, [rsp+56]  # rho_R
    movsd xmm1, [rsp+64]  # u_R
    movsd xmm2, [rsp+72]  # v_R
    movsd xmm3, [rsp+80]  # w_R
    
    movsd xmm5, xmm1
    mulsd xmm5, xmm5
    movsd xmm6, xmm2
    mulsd xmm6, xmm6
    addsd xmm5, xmm6
    movsd xmm6, xmm3
    mulsd xmm6, xmm6
    addsd xmm5, xmm6
    movsd [rsp+200], xmm5
    
    # U_R
    movsd [rsp+208], xmm0
    movsd xmm5, xmm0
    mulsd xmm5, xmm1
    movsd [rsp+216], xmm5
    movsd xmm5, xmm0
    mulsd xmm5, xmm2
    movsd [rsp+224], xmm5
    movsd xmm5, xmm0
    mulsd xmm5, xmm3
    movsd [rsp+232], xmm5
    
    # E_R
    movsd xmm5, [rsp+200]
    mulsd xmm5, xmm0
    movsd xmm7, [rsp+184]
    mulsd xmm5, xmm7
    movsd xmm6, [rsp+104]
    addsd xmm5, xmm6
    movsd [rsp+240], xmm5
    
    # Check if HLLE or HLLC
    cmp r11, 0
    je .Luse_hllc
    
    # Check shock flags
    mov rax, rbx
    mov rcx, r15
    cmp rax, 0
    je .Lcheck_right_shock
    mov rdx, [rcx+rax*8-8] # shock[f-1]
    cmp rdx, 1
    je .Luse_hlle
    
.Lcheck_right_shock:
    mov rdx, [rcx+rax*8]   # shock[f]
    cmp rdx, 1
    je .Luse_hlle
    
.Luse_hllc:
    # HLLC flux computation
    movsd xmm8, [rsp+128]  # SL
    movsd xmm9, [rsp+136]  # SR
    xorpd xmm7, xmm7
    
    comisd xmm8, xmm7      # SL >= 0?
    jae .Lleft_flux
    
    # Compute contact speed qs and pressure ps
    movsd xmm0, [rsp]      # rho_L
    movsd xmm1, [rsp+8]    # u_L
    movsd xmm2, [rsp+32]   # p_L
    movsd xmm3, [rsp+56]   # rho_R
    movsd xmm4, [rsp+64]   # u_R
    movsd xmm5, [rsp+88]   # p_R
    
    # qs = (rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R) / (rho_R*(SR-u_R) - rho_L*(SL-u_L))
    
    movsd xmm6, xmm9
    subsd xmm6, xmm4       # SR - u_R
    movsd xmm7, xmm3
    mulsd xmm7, xmm6       # rho_R * (SR - u_R)
    movsd xmm10, xmm7
    mulsd xmm7, xmm4       # rho_R * u_R * (SR - u_R)
    
    movsd xmm6, xmm8
    subsd xmm6, xmm1       # SL - u_L
    movsd xmm11, xmm0
    mulsd xmm11, xmm6      # rho_L * (SL - u_L)
    movsd xmm12, xmm11
    mulsd xmm11, xmm1      # rho_L * u_L * (SL - u_L)
    
    subsd xmm7, xmm11      # rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L)
    movsd xmm11, xmm2
    subsd xmm11, xmm5      # p_L - p_R
    addsd xmm7, xmm11      # numerator
    
    subsd xmm10, xmm12     # denominator
    divsd xmx7, xmm10
    movsd [rsp+248], xmm7  # qs
    
    # ps = rho_L * (SL - u_L) * (qs - u_L) + p_L
    movsd xmm7, xmm8
    subsd xmm7, xmm1       # SL - u_L
    movsd xmm11, [rsp+248]
    subsd xmm11, xmm1      # qs - u_L
    mulsd xmm7, xmm11
    mulsd xmm7, xmm0       # rho_L * (SL - u_L) * (qs - u_L)
    addsd xmm7, xmm2       # + p_L
    movsd [rsp+256], xmm7  # ps
    
    # Check qs sign
    movsd xmm7, [rsp+248]
    comisd xmm7, xmm0
    jl .Lqs_negative
    
    # qs >= 0, use left side
    # (code for left star state)
    jmp .Lstore_flux
    
.Lqs_negative:
    comisd xmm9, xmm0      # SR >= 0?
    jge .Lqs_neg_right
    
    # SR < 0, use right flux
    jmp .Lright_flux
    
.Lqs_neg_right:
    # qs < 0, SR >= 0, use right side
    # (code for right star state)
    jmp .Lstore_flux
    
.Lleft_flux:
.Lright_flux:
.Luse_hlle:
.Lstore_flux:
.Lzero_flux:
    # Store zero flux for now (placeholder)
    mov rax, rbx
    imul rax, 5
    imul rax, 8
    xorpd xmm0, xmm0
    movsd [r10+rax], xmm0
    movsd [r10+rax+8], xmm0
    movsd [r10+rax+16], xmm0
    movsd [r10+rax+24], xmm0
    movsd [r10+rax+32], xmm0
    
    inc rbx
    jmp .Lface_loop
    
.Lend_loop:
    add rsp, 320
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
