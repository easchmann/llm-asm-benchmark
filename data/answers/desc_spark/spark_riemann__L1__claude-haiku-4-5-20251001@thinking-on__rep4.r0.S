.section .text
.globl spark_riemann

spark_riemann:
    # Arguments: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
    push rbp
    mov rbp, rsp
    sub rsp, 400
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov r12, rdi            # n
    mov r13, rsi            # qm
    mov r14, rdx            # qp
    mov r15, rcx            # shock
    mov rbx, r8             # hybrid
    movsd [rsp + 384], xmm0 # tiny
    
    xor r10d, r10d          # f = 0
    
.L_loop:
    cmp r10d, r12d
    jg .L_end
    
    # Load L state: qp[7*(f+1) ... 7*(f+1)+6]
    mov rax, r10
    imul rax, 56            # 7*8 = 56
    movsd xmm1, [r14 + rax]
    movsd [rsp], xmm1       # rho_L at rsp+0
    movsd xmm1, [r14 + rax + 8]
    movsd [rsp + 8], xmm1   # u_L
    movsd xmm1, [r14 + rax + 16]
    movsd [rsp + 16], xmm1  # v_L
    movsd xmm1, [r14 + rax + 24]
    movsd [rsp + 24], xmm1  # w_L
    movsd xmm1, [r14 + rax + 32]
    movsd [rsp + 32], xmm1  # p_L
    movsd xmm1, [r14 + rax + 40]
    movsd [rsp + 40], xmm1  # gamma_L
    movsd xmm1, [r14 + rax + 48]
    movsd [rsp + 48], xmm1  # re_L
    
    # Load R state: qm[7*(f+2) ... 7*(f+2)+6]
    mov rax, r10
    add rax, 1
    imul rax, 56
    movsd xmm1, [r13 + rax]
    movsd [rsp + 56], xmm1  # rho_R
    movsd xmm1, [r13 + rax + 8]
    movsd [rsp + 64], xmm1  # u_R
    movsd xmm1, [r13 + rax + 16]
    movsd [rsp + 72], xmm1  # v_R
    movsd xmm1, [r13 + rax + 24]
    movsd [rsp + 80], xmm1  # w_R
    movsd xmm1, [r13 + rax + 32]
    movsd [rsp + 88], xmm1  # p_R
    movsd xmm1, [r13 + rax + 40]
    movsd [rsp + 96], xmm1  # gamma_R
    movsd xmm1, [r13 + rax + 48]
    movsd [rsp + 104], xmm1 # re_R
    
    # Check bounds
    xorpd xmm0, xmm0
    movsd xmm15, [rsp + 384]
    
    movsd xmm2, [rsp]
    comisd xmm2, xmm0
    jbe .L_check_rho_R
    comisd xmm2, xmm15
    jae .L_check_rho_R
    jmp .L_skip
.L_check_rho_R:
    movsd xmm2, [rsp + 56]
    comisd xmm2, xmm0
    jbe .L_check_p_L
    comisd xmm2, xmm15
    jae .L_check_p_L
    jmp .L_skip
.L_check_p_L:
    movsd xmm2, [rsp + 32]
    comisd xmm2, xmm0
    jbe .L_check_p_R
    comisd xmm2, xmm15
    jae .L_check_p_R
    jmp .L_skip
.L_check_p_R:
    movsd xmm2, [rsp + 88]
    comisd xmm2, xmm0
    jbe .L_compute
    comisd xmm2, xmm15
    jae .L_compute
    jmp .L_skip
    
.L_compute:
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd xmm1, [rsp + 40]
    mulsd xmm1, [rsp + 32]
    divsd xmm1, [rsp]
    sqrtsd xmm1, xmm1
    movsd [rsp + 112], xmm1
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd xmm1, [rsp + 96]
    mulsd xmm1, [rsp + 88]
    divsd xmm1, [rsp + 56]
    sqrtsd xmm1, xmm1
    movsd [rsp + 120], xmm1
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd xmm1, [rsp + 8]
    subsd xmm1, [rsp + 112]
    movsd xmm2, [rsp + 64]
    subsd xmm2, [rsp + 120]
    minsd xmm1, xmm2
    movsd [rsp + 128], xmm1
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd xmm1, [rsp + 8]
    addsd xmm1, [rsp + 112]
    movsd xmm2, [rsp + 64]
    addsd xmm2, [rsp + 120]
    maxsd xmm1, xmm2
    movsd [rsp + 136], xmm1
    
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd xmm1, [rsp + 8]
    mulsd xmm1, xmm1
    movsd xmm2, [rsp + 16]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    movsd xmm2, [rsp + 24]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    mulsd xmm1, [rsp]
    mulsd xmm1, qword ptr [.dconst + 0]
    addsd xmm1, [rsp + 48]
    movsd [rsp + 144], xmm1
    
    # E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R
    movsd xmm1, [rsp + 64]
    mulsd xmm1, xmm1
    movsd xmm2, [rsp + 72]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    movsd xmm2, [rsp + 80]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    mulsd xmm1, [rsp + 56]
    mulsd xmm1, qword ptr [.dconst + 0]
    addsd xmm1, [rsp + 104]
    movsd [rsp + 152], xmm1
    
    # Check if hybrid and shock
    test rbx, rbx
    jz .L_hllc
    mov rax, r10
    add rax, 1
    mov rcx, [r15 + rax*8]
    test rcx, rcx
    jnz .L_hlle
    mov rax, r10
    add rax, 2
    mov rcx, [r15 + rax*8]
    test rcx, rcx
    jz .L_hllc
    
.L_hlle:
    xorpd xmm0, xmm0
    movsd xmm1, [rsp + 128]
    comisd xmm1, xmm0
    ja .L_flux_L
    movsd xmm1, [rsp + 136]
    comisd xmm1, xmm0
    jb .L_flux_R
    jmp .L_flux_avg
    
.L_hllc:
    xorpd xmm0, xmm0
    movsd xmm1, [rsp + 128]
    comisd xmm1, xmm0
    jae .L_flux_L
    movsd xmm1, [rsp + 136]
    comisd xmm1, xmm0
    jb .L_flux_R
    
    # Compute qs
    movsd xmm1, [rsp + 136]
    subsd xmm1, [rsp + 64]
    movsd [rsp + 160], xmm1
    movsd xmm2, [rsp + 56]
    mulsd xmm2, xmm1
    
    movsd xmm1, [rsp + 128]
    subsd xmm1, [rsp + 8]
    movsd [rsp + 168], xmm1
    movsd xmm3, [rsp]
    mulsd xmm3, xmm1
    
    movsd xmm1, xmm2
    mulsd xmm1, [rsp + 64]
    movsd xmm4, xmm3
    mulsd xmm4, [rsp + 8]
    subsd xmm1, xmm4
    movsd xmm4, [rsp + 32]
    movsd xmm5, [rsp + 88]
    subsd xmm4, xmm5
    addsd xmm1, xmm4
    
    subsd xmm2, xmm3
    divsd xmm1, xmm2
    movsd [rsp + 176], xmm1
    
    # ps = rho_L*(SL - u_L)*(qs - u_L) + p_L
    movsd xmm1, xmm3
    movsd xmm2, [rsp + 176]
    subsd xmm2, [rsp + 8]
    mulsd xmm1, xmm2
    addsd xmm1, [rsp + 32]
    movsd [rsp + 184], xmm1
    
    # Choose K and S
    xorpd xmm0, xmm0
    movsd xmm1, [rsp + 176]
    comisd xmm1, xmm0
    jae .L_qs_pos
    movsd xmm1, [rsp + 136]
    comisd xmm1, xmm0
    jae .L_k_r
    jmp .L_flux_R
.L_qs_pos:
.L_k_r:
.L_flux_L:
    movsd xmm1, [rsp]
    mulsd xmm1, [rsp + 8]
    movsd [rsp + 200], xmm1
    
    movsd xmm1, [rsp]
    mulsd xmm1, [rsp + 8]
    mulsd xmm1, [rsp + 8]
    addsd xmm1, [rsp + 32]
    movsd [rsp + 208], xmm1
    
    movsd xmm1, [rsp]
    mulsd xmm1, [rsp + 8]
    mulsd xmm1, [rsp + 16]
    movsd [rsp + 216], xmm1
    
    movsd xmm1, [rsp]
    mulsd xmm1, [rsp + 8]
    mulsd xmm1, [rsp + 24]
    movsd [rsp + 224], xmm1
    
    movsd xmm1, [rsp + 144]
    addsd xmm1, [rsp + 32]
    mulsd xmm1, [rsp + 8]
    movsd [rsp + 232], xmm1
    
    jmp .L_store
    
.L_flux_r:
    movsd xmm1, [rsp + 56]
    mulsd xmm1, [rsp + 64]
    movsd [rsp + 200], xmm1
    
    movsd xmm1, [rsp + 56]
    mulsd xmm1, [rsp + 64]
    mulsd xmm1, [rsp + 64]
    addsd xmm1, [rsp + 88]
    movsd [rsp + 208], xmm1
    
    movsd xmm1, [rsp + 56]
    mulsd xmm1, [rsp + 64]
    mulsd xmm1, [rsp + 72]
    movsd [rsp + 216], xmm1
    
    movsd xmm1, [rsp + 56]
    mulsd xmm1, [rsp + 64]
    mulsd xmm1, [rsp + 80]
    movsd [rsp + 224], xmm1
    
    movsd xmm1, [rsp + 152]
    addsd xmm1, [rsp + 88]
    mulsd xmm1, [rsp + 64]
    movsd [rsp + 232], xmm1
    
    jmp .L_store
    
.L_flux_avg:
    jmp .L_flux_L
    
.L_skip:
    xorpd xmm0, xmm0
    movsd [rsp + 200], xmm0
    movsd [rsp + 208], xmm0
    movsd [rsp + 216], xmm0
    movsd [rsp + 224], xmm0
    movsd [rsp + 232], xmm0
    
.L_store:
    mov rax, r10
    imul rax, 40
    movsd xmm1, [rsp + 200]
    movsd [r9 + rax], xmm1
    movsd xmm1, [rsp + 208]
    movsd [r9 + rax + 8], xmm1
    movsd xmm1, [rsp + 216]
    movsd [r9 + rax + 16], xmm1
    movsd xmm1, [rsp + 224]
    movsd [r9 + rax + 24], xmm1
    movsd xmm1, [rsp + 232]
    movsd [r9 + rax + 32], xmm1
    
    inc r10d
    jmp .L_loop
    
.L_end:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    add rsp, 400
    pop rbp
    ret

.section .data
.dconst:
    .double 0.5
