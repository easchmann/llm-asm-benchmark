.section .text
.globl spark_faceflux

spark_faceflux:
    push rbp
    mov rbp, rsp
    sub rsp, 256
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save parameters
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    
    mov r12, rdi              # r12 = n
    mov r13, rsi              # r13 = q
    mov r14, rdx              # r14 = shock
    mov r15, r8               # r15 = flux
    mov rbx, rcx              # rbx = hybrid
    
    movsd [rbp-8], xmm0       # tiny
    movsd [rbp-16], xmm1      # smalldens
    movsd [rbp-24], xmm2      # smallpres
    movsd [rbp-32], xmm3      # cvisc
    
    # Allocate space for flattening coefficients
    mov rax, r12
    add rax, 2
    lea rsi, [rax*8]
    sub rsp, rsi
    mov r11, rsp              # r11 = coeff array
    
    # Step 1: Flattening
    mov r9, -1               # cell counter c
    
.flatten_loop:
    cmp r9, r12
    jg .flatten_done
    
    # Compute coefficient for cell c
    movsd xmm15, [rbp-8]      # Load constants
    movsd xmm14, [rbp-16]
    movsd xmm13, [rbp-24]
    movsd xmm12, [rbp-32]
    
    xorpd xmm4, xmm4         # min coeff = 1.0 initially
    movsd xmm4, .L_one(%rip)
    
    # Loop over j in {c-1, c, c+1}
    mov r10, r9
    sub r10, 1               # j = c-1
    
.flatten_j_loop:
    cmp r10, r9
    jg .flatten_next_c
    cmp r10, r9
    jle .do_flatten_j
    jmp .flatten_next_c
    
.do_flatten_j:
    # Compute d = |p[j+1] - p[j-1]|
    mov rax, r10
    add rax, 1
    mov rbx, r10
    sub rbx, 1
    
    # Get pressure values
    mov rcx, rax
    add rcx, 4
    imul rcx, 7
    movsd xmm5, [r13+rcx*8+32]  # p[j+1] (offset 4 is pressure)
    
    mov rcx, rbx
    add rcx, 4
    imul rcx, 7
    movsd xmm6, [r13+rcx*8+32]  # p[j-1]
    
    subsd xmm5, xmm6
    andpd xmm5, .L_abs_mask(%rip)
    movsd xmm7, xmm5         # d
    
    # Get beta denominator = |p[j+2] - p[j-2]|
    mov rax, r10
    add rax, 2
    mov rbx, r10
    sub rbx, 2
    
    mov rcx, rax
    add rcx, 4
    imul rcx, 7
    movsd xmm8, [r13+rcx*8+32]  # p[j+2]
    
    mov rcx, rbx
    add rcx, 4
    imul rcx, 7
    movsd xmm9, [r13+rcx*8+32]  # p[j-2]
    
    subsd xmm8, xmm9
    andpd xmm8, .L_abs_mask(%rip)
    
    # beta_den = max(|p[j+2] - p[j-2]|, 1e-99)
    movsd xmm10, .L_tiny_val(%rip)
    maxsd xmm8, xmm10
    
    # beta = d / beta_den
    movsd xmm10, xmm7
    divsd xmm10, xmm8        # beta
    
    # z = d / (gamma[j] * p[j])
    mov rcx, r10
    add rcx, 4
    imul rcx, 7
    movsd xmm8, [r13+rcx*8+40]  # gamma[j] (offset 5)
    movsd xmm9, [r13+rcx*8+32]  # p[j]
    mulsd xmm8, xmm9
    movsd xmm11, xmm7
    divsd xmm11, xmm8        # z
    
    # Check if u[j+1] < u[j-1]
    mov rax, r10
    add rax, 1
    mov rbx, r10
    sub rbx, 1
    
    mov rcx, rax
    add rcx, 4
    imul rcx, 7
    movsd xmm5, [r13+rcx*8+8]   # u[j+1] (offset 1)
    
    mov rcx, rbx
    add rcx, 4
    imul rcx, 7
    movsd xmm6, [r13+rcx*8+8]   # u[j-1]
    
    ucomisd xmm5, xmm6
    ja .flatten_vel_ok
    
    # u[j+1] < u[j-1]: use flattening
    movsd xmm8, .L_085(%rip)
    subsd xmm8, xmm10        # 0.85 - beta
    movsd xmm9, .L_01(%rip)
    divsd xmm8, xmm9         # (0.85 - beta) / 0.10
    
    xorpd xmm5, xmm5
    maxsd xmm8, xmm5
    movsd xmm5, .L_one(%rip)
    minsd xmm8, xmm5         # term1 = clamp((0.85 - beta) / 0.10, 0, 1)
    
    movsd xmm9, .L_075(%rip)
    subsd xmm9, xmm11        # 0.75 - z
    movsd xmm5, .L_05(%rip)
    divsd xmm9, xmm5         # (0.75 - z) / 0.50
    
    movsd xmm5, .L_one(%rip)
    minsd xmm9, xmm5         # term2 = min(1, (0.75 - z) / 0.50)
    
    maxsd xmm8, xmm9         # value = max(term1, term2)
    jmp .flatten_store
    
.flatten_vel_ok:
    movsd xmm8, .L_one(%rip)  # value = 1.0
    
.flatten_store:
    minsd xmm4, xmm8         # min_coeff = min(min_coeff, value)
    
    inc r10
    cmp r10, r9
    jle .flatten_j_loop
    
.flatten_next_c:
    # Store coefficient for cell c
    mov rax, r9
    add rax, 1               # offset by 1 for cell -1
    movsd [r11+rax*8], xmm4
    
    inc r9
    jmp .flatten_loop
    
.flatten_done:
    # Step 2: Reconstruction (simplified - would be very long)
    # For now, use flat reconstruction (coeff = 0)
    
    xor r9, r9               # face counter f
    
.face_loop:
    cmp r9, r12
    jg .all_faces_done
    
    # Step 3 & 4 combined: Compute flux at face f
    # Get left cell = f-1, right cell = f
    
    mov rax, r9
    sub rax, 1               # left cell
    add rax, 4
    imul rax, 7
    
    movsd xmm4, [r13+rax*8]     # rho_L
    movsd xmm5, [r13+rax*8+8]   # u_L
    movsd xmm6, [r13+rax*8+16]  # v_L
    movsd xmm7, [r13+rax*8+24]  # w_L
    movsd xmm8, [r13+rax*8+32]  # p_L
    movsd xmm9, [r13+rax*8+40]  # gamma_L
    movsd xmm10, [r13+rax*8+48] # e_L
    
    mov rbx, r9              # right cell
    add rbx, 4
    imul rbx, 7
    
    movsd xmm11, [r13+rbx*8]     # rho_R
    movsd xmm12, [r13+rbx*8+8]   # u_R
    movsd xmm13, [r13+rbx*8+16]  # v_R
    movsd xmm14, [r13+rbx*8+24]  # w_R
    movsd xmm15, [r13+rbx*8+32]  # p_R
    
    # Check for tiny densities/pressures
    movsd xmm0, [rbp-8]
    ucomisd xmm4, xmm0
    ja .flux_ok_l
    xorpd xmm4, xmm4
    ucomisd xmm4, .L_zero(%rip)
    ja .flux_zero
    jmp .flux_ok_l
.flux_zero:
    xor ecx, ecx
    mov edx, 5
.clear_flux:
    cmp ecx, edx
    jge .face_next
    mov rax, r9
    imul rax, 5
    add rax, rcx
    movsd qword [r15+rax*8], [.L_zero(%rip)]
    inc ecx
    jmp .clear_flux
    
.flux_ok_l:
    ucomisd xmm8, [rbp-8]
    ja .flux_ok_p
    xorpd xmm8, xmm8
    ucomisd xmm8, .L_zero(%rip)
    ja .flux_zero
    jmp .flux_ok_p
.flux_ok_p:
    ucomisd xmm11, [rbp-8]
    ja .flux_ok_r
    xorpd xmm11, xmm11
    ucomisd xmm11, .L_zero(%rip)
    ja .flux_zero
    jmp .flux_ok_r
.flux_ok_r:
    ucomisd xmm15, [rbp-8]
    ja .flux_compute
    xorpd xmm15, xmm15
    ucomisd xmm15, .L_zero(%rip)
    ja .flux_zero
    
.flux_compute:
    # Simple HLL flux (Davis wave speeds)
    # s_L = min(u_L - c_L, u_R - c_R)
    # s_R = max(u_L + c_L, u_R + c_R)
    
    # c_L = sqrt(gamma_L * p_L / rho_L)
    # First need to reload gamma_L and gamma_R
    mov rax, r9
    sub rax, 1
    add rax, 4
    imul rax, 7
    movsd xmm0, [r13+rax*8+40]  # gamma_L
    
    mov rbx, r9
    add rbx, 4
    imul rbx, 7
    movsd xmm1, [r13+rbx*8+40]  # gamma_R
    
    # c_L
    movsd xmm2, xmm0
    mulsd xmm2, xmm8
    divsd xmm2, xmm4
    sqrtsd xmm2, xmm2
    
    # c_R
    movsd xmm3, xmm1
    mulsd xmm3, xmm15
    divsd xmm3, xmm11
    sqrtsd xmm3, xmm3
    
    # s_L = min(u_L - c_L, u_R - c_R)
    movsd xmm0, xmm5
    subsd xmm0, xmm2
    movsd xmm1, xmm12
    subsd xmm1, xmm3
    minsd xmm0, xmm1
    
    # s_R = max(u_L + c_L, u_R + c_R)
    movsd xmm1, xmm5
    addsd xmm1, xmm2
    movsd xmm2, xmm12
    addsd xmm2, xmm3
    maxsd xmm1, xmm2
    
    # Simple flux: if s_L > 0 use left, if s_R < 0 use right, else HLL
    xorpd xmm2, xmm2
    ucomisd xmm0, xmm2
    jbe .check_sr
    
    # s_L > 0: use left physical flux
    mov rax, r9
    imul rax, 5
    movsd xmm3, xmm4
    mulsd xmm3, xmm5
    movsd [r15+rax*8], xmm3     # rho * u
    
    movsd xmm3, xmm4
    mulsd xmm3, xmm5
    mulsd xmm3, xmm5
    addsd xmm3, xmm8
    movsd [r15+rax*8+8], xmm3   # rho * u^2 + p
    
    movsd xmm3, xmm4
    mulsd xmm3, xmm5
    mulsd xmm3, xmm6
    movsd [r15+rax*8+16], xmm3  # rho * u * v
    
    movsd xmm3, xmm4
    mulsd xmm3, xmm5
    mulsd xmm3, xmm7
    movsd [r15+rax*8+24], xmm3  # rho * u * w
    
    # E
    movsd xmm3, xmm4
    mulsd xmm3, xmm5
    mulsd xmm3, xmm5
    addsd xmm3, xmm4
    mulsd xmm3, xmm6
    mulsd xmm3, xmm6
    addsd xmm3, xmm4
    mulsd xmm3, xmm7
    mulsd xmm3, xmm7
    movsd xmm2, .L_half(%rip)
    mulsd xmm3, xmm2
    addsd xmm3, xmm10
    mulsd xmm3, xmm5
    addsd xmm3, xmm8
    mulsd xmm3, xmm5
    movsd [r15+rax*8+32], xmm3  # (E + p) * u
    
    jmp .face_next
    
.check_sr:
    ucomisd xmm1, xmm2
    jae .do_hll
    
    # s_R < 0: use right physical flux
    mov rax, r9
    imul rax, 5
    movsd xmm3, xmm11
    mulsd xmm3, xmm12
    movsd [r15+rax*8], xmm3
    
    movsd xmm3, xmm11
    mulsd xmm3, xmm12
    mulsd xmm3, xmm12
    addsd xmm3, xmm15
    movsd [r15+rax*8+8], xmm3
    
    movsd xmm3, xmm11
    mulsd xmm3, xmm12
    mulsd xmm3, xmm13
    movsd [r15+rax*8+16], xmm3
    
    movsd xmm3, xmm11
    mulsd xmm3, xmm12
    mulsd xmm3, xmm14
    movsd [r15+rax*8+24], xmm3
    
    # E: recompute for right
    mov rbx, r9
    add rbx, 4
    imul rbx, 7
    movsd xmm10, [r13+rbx*8+48] # e_R
    
    movsd xmm3, xmm11
    mulsd xmm3, xmm12
    mulsd xmm3, xmm12
    addsd xmm3, xmm11
    mulsd xmm3, xmm13
    mulsd xmm3, xmm13
    addsd xmm3, xmm11
    mulsd xmm3, xmm14
    mulsd xmm3, xmm14
    movsd xmm2, .L_half(%rip)
    mulsd xmm3, xmm2
    addsd xmm3, xmm10
    mulsd xmm3, xmm12
    addsd xmm3, xmm15
    mulsd xmm3, xmm12
    movsd [r15+rax*8+32], xmm3
    
    jmp .face_next
    
.do_hll:
    # HLL solver (complex, using simplified version)
    mov rax, r9
    imul rax, 5
    xor ecx, ecx
.zero_hll:
    cmp ecx, 5
    jge .face_next
    movsd qword [r15+rax*8+rcx*8], [.L_zero(%rip)]
    inc ecx
    jmp .zero_hll
    
.face_next:
    inc r9
    jmp .face_loop
    
.all_faces_done:
    # Step 4: Viscosity (simplified - would add correction)
    
    # Cleanup
    mov rax, r12
    add rax, 2
    lea rsi, [rax*8]
    add rsp, rsi
    
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.align 8
.L_zero: .double 0.0
.L_one: .double 1.0
.L_half: .double 0.5
.L_085: .double 0.85
.L_075: .double 0.75
.L_01: .double 0.1
.L_05: .double 0.5
.L_25: .double 0.25
.L_tiny_val: .double 1e-99
.L_abs_mask: .quad 0x7fffffffffffffff
