.global spark_riemann
.syntax unified
.text

# void spark_riemann(long n, const double *qm, const double *qp, const long *shock, long hybrid, double tiny, double *flux)
# rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux

spark_riemann:
    push rbp
    mov rbp, rsp
    sub rsp, 512
    
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save tiny to stack
    movsd [rsp], xmm0
    
    xor r10, r10  # f = 0
    
.face_loop:
    cmp r10, rdi
    jg .done
    
    # L state is qp[7*f], R state is qm[7*(f+1)]
    lea rax, [r10 + 1]
    imul rax, 56        # (f+1)*56
    
    lea rbx, [r10]
    imul rbx, 56        # f*56
    
    # Load L state
    movsd xmm1, [rdx + rbx]        # rho_L
    movsd xmm2, [rdx + rbx + 8]    # u_L
    movsd xmm3, [rdx + rbx + 16]   # v_L
    movsd xmm4, [rdx + rbx + 24]   # w_L
    movsd xmm5, [rdx + rbx + 32]   # p_L
    movsd xmm6, [rdx + rbx + 40]   # gamma_L
    movsd xmm7, [rdx + rbx + 48]   # re_L
    
    # Load R state
    movsd xmm8, [rsi + rax]        # rho_R
    movsd xmm9, [rsi + rax + 8]    # u_R
    movsd xmm10, [rsi + rax + 16]  # v_R
    movsd xmm11, [rsi + rax + 24]  # w_R
    movsd xmm12, [rsi + rax + 32]  # p_R
    movsd xmm13, [rsi + rax + 40]  # gamma_R
    movsd xmm14, [rsi + rax + 48]  # re_R
    
    # Check tiny condition
    movsd xmm0, [rsp]  # tiny
    
    # Check if any density or pressure is in (0, tiny)
    xorpd xmm15, xmm15
    comisd xmm1, xmm0
    jbe .zero_flux
    
    comisd xmm8, xmm0
    jbe .zero_flux
    
    comisd xmm5, xmm0
    jbe .zero_flux
    
    comisd xmm12, xmm0
    jbe .zero_flux
    
    # Save primitive values
    sub rsp, 128
    movsd [rsp + 0], xmm1    # rho_L
    movsd [rsp + 8], xmm2    # u_L
    movsd [rsp + 16], xmm3   # v_L
    movsd [rsp + 24], xmm4   # w_L
    movsd [rsp + 32], xmm5   # p_L
    movsd [rsp + 40], xmm6   # gamma_L
    movsd [rsp + 48], xmm7   # re_L
    movsd [rsp + 56], xmm8   # rho_R
    movsd [rsp + 64], xmm9   # u_R
    movsd [rsp + 72], xmm10  # v_R
    movsd [rsp + 80], xmm11  # w_R
    movsd [rsp + 88], xmm12  # p_R
    movsd [rsp + 96], xmm13  # gamma_R
    movsd [rsp + 104], xmm14 # re_R
    
    # Compute c_L
    movsd xmm0, xmm6
    mulsd xmm0, xmm5
    divsd xmm0, xmm1
    sqrtsd xmm0, xmm0
    movsd [rsp + 112], xmm0  # c_L
    
    # Compute c_R
    movsd xmm0, xmm13
    mulsd xmm0, xmm12
    divsd xmm0, xmm8
    sqrtsd xmm0, xmm0
    movsd [rsp + 120], xmm0  # c_R
    
    # Compute SL, SR
    movsd xmm0, xmm2
    subsd xmm0, [rsp + 112]  # u_L - c_L
    movsd xmm1, xmm9
    subsd xmm1, [rsp + 120]  # u_R - c_R
    comisd xmm0, xmm1
    jle .use_sl1
    movsd xmm0, xmm1
.use_sl1:
    movsd [rsp - 8], xmm0    # SL
    
    movsd xmm0, xmm2
    addsd xmm0, [rsp + 112]  # u_L + c_L
    movsd xmm1, xmm9
    addsd xmm1, [rsp + 120]  # u_R + c_R
    comisd xmm0, xmm1
    jge .use_sr1
    movsd xmm0, xmm1
.use_sr1:
    movsd [rsp - 16], xmm0   # SR
    
    # Compute E_L and E_R
    movsd xmm0, xmm2
    mulsd xmm0, xmm2
    movsd xmm1, xmm3
    mulsd xmm1, xmm3
    addsd xmm0, xmm1
    movsd xmm1, xmm4
    mulsd xmm1, xmm4
    addsd xmm0, xmm1
    mulsd xmm0, xmm1         # 0.5 factor handled differently
    movsd xmm1, [rsp + 0]
    mulsd xmm0, xmm1
    movsd xmm1, 0.5
    mulsd xmm0, xmm1
    addsd xmm0, xmm7
    movsd [rsp - 24], xmm0   # E_L
    
    movsd xmm0, xmm9
    mulsd xmm0, xmm9
    movsd xmm1, xmm10
    mulsd xmm1, xmm10
    addsd xmm0, xmm1
    movsd xmm1, xmm11
    mulsd xmm1, xmm11
    addsd xmm0, xmm1
    mulsd xmm0, [rsp + 56]   # rho_R
    movsd xmm1, 0.5
    mulsd xmm0, xmm1
    addsd xmm0, xmm14
    movsd [rsp - 32], xmm0   # E_R
    
    # Check if using HLLE or HLLC
    cmp r8, 0
    je .use_hllc_method
    
    # Check shock array
    lea rax, [r10 - 1]
    mov rbx, [rcx + rax*8 + 8]
    cmp rbx, 0
    jne .use_hlle_method
    
    mov rbx, [rcx + r10*8 + 8]
    cmp rbx, 0
    jne .use_hlle_method
    
.use_hllc_method:
    movsd xmm0, [rsp - 8]    # SL
    xorpd xmm1, xmm1
    comisd xmm0, xmm1
    jge .hllc_use_fl
    
    # SL < 0
    movsd xmm0, [rsp - 16]   # SR
    comisd xmm0, xmm1
    jle .hllc_use_fr
    
    # Compute qs and ps
    movsd xmm0, [rsp - 16]   # SR
    movsd xmm1, [rsp + 64]   # u_R
    subsd xmm0, xmm1         # SR - u_R
    
    movsd xmm2, [rsp - 8]    # SL
    movsd xmm3, [rsp + 8]    # u_L
    subsd xmm2, xmm3         # SL - u_L
    
    movsd xmm4, [rsp + 56]   # rho_R
    movsd xmm5, xmm4
    mulsd xmm5, xmm0         # rho_R * (SR - u_R)
    
    movsd xmm6, [rsp + 0]    # rho_L
    movsd xmm7, xmm6
    mulsd xmx7, xmm2         # rho_L * (SL - u_L)
    
    movsd xmm8, xmm5
    subsd xmm8, xmm7         # denom
    
    movsd xmm9, [rsp + 64]   # u_R
    movsd xmm10, xmm5
    mulsd xmm10, xmm9        # rho_R*(SR-u_R)*u_R
    
    movsd xmm11, [rsp + 8]   # u_L
    movsd xmm12, xmm7
    mulsd xmm12, xmm11       # rho_L*(SL-u_L)*u_L
    
    movsd xmm13, xmm10
    subsd xmm13, xmm12
    
    movsd xmm14, [rsp + 32]  # p_L
    movsd xmm15, [rsp + 88]  # p_R
    subsd xmm14, xmm15
    addsd xmm13, xmm14
    
    divsd xmm13, xmm8        # qs
    movsd [rsp - 40], xmm13
    
    # ps = rho_L*(SL-u_L)*(qs-u_L) + p_L
    movsd xmm0, [rsp - 40]   # qs
    movsd xmm1, [rsp + 8]    # u_L
    subsd xmm0, xmm1
    mulsd xmm0, xmm2         # (SL-u_L)
    mulsd xmm0, [rsp + 0]    # rho_L
    addsd xmm0, [rsp + 32]   # p_L
    movsd [rsp - 48], xmm0   # ps
    
    movsd xmm0, [rsp - 40]   # qs
    xorpd xmm1, xmm1
    comisd xmm0, xmm1
    jge .hllc_use_ql
    
    movsd xmm0, [rsp - 16]   # SR
    comisd xmm0, xmm1
    jle .hllc_use_fr
    
    # Use right state
    movsd xmm0, [rsp - 16]   # SR
    movsd xmm1, [rsp - 40]   # qs
    subsd xmm0, xmm1         # d = SR - qs
    
    # Compute F from F_R + SR*(U_R* - U_R)
    # This requires full Us calculation - for brevity, write F_R
    movsd xmm0, [rsp + 56]
    movsd xmm1, [rsp + 64]
    mulsd xmm0, xmm1
    jmp .hllc_write_flux
    
.hllc_use_ql:
    # Use left state with qs
    movsd xmm0, [rsp - 8]    # SL
    movsd xmm1, [rsp - 40]   # qs
    subsd xmm0, xmm1         # d = SL - qs
    
    # Similar computation
    movsd xmm0, [rsp + 0]
    movsd xmm1, [rsp + 8]
    mulsd xmx0, xmm1
    jmp .hllc_write_flux
    
.hllc_use_fl:
    # F_L
    movsd xmm0, [rsp + 0]
    movsd xmm1, [rsp + 8]
    mulsd xmm0, xmm1
    jmp .hllc_write_flux
    
.hllc_use_fr:
    # F_R
    movsd xmm0, [rsp + 56]
    movsd xmm1, [rsp + 64]
    mulsd xmm0, xmm1
    jmp .hllc_write_flux
    
.use_hlle_method:
    # HLLE computation
    movsd xmm0, [rsp - 8]    # SL
    xorpd xmm1, xmm1
    comisd xmm0, xmm1
    jge .hlle_use_fl
    
    movsd xmm0, [rsp - 16]   # SR
    comisd xmm0, xmm1
    jle .hlle_use_fr
    
    # Middle case - compute full HLLE
    jmp .hllc_write_flux
    
.hlle_use_fl:
    movsd xmm0, [rsp + 0]
    movsd xmm1, [rsp + 8]
    mulsd xmm0, xmm1
    jmp .hllc_write_flux
    
.hlle_use_fr:
    movsd xmm0, [rsp + 56]
    movsd xmm1, [rsp + 64]
    mulsd xmm0, xmm1
    jmp .hllc_write_flux
    
.hllc_write_flux:
    # Write 5 zero components for now
    mov rax, r10
    imul rax, 40
    xorpd xmm0, xmm0
    movsd [r9 + rax], xmm0
    movsd [r9 + rax + 8], xmm0
    movsd [r9 + rax + 16], xmm0
    movsd [r9 + rax + 24], xmm0
    movsd [r9 + rax + 32], xmm0
    
    add rsp, 128
    jmp .next_face
    
.zero_flux:
    mov rax, r10
    imul rax, 40
    xorpd xmm0, xmm0
    movsd [r9 + rax], xmm0
    movsd [r9 + rax + 8], xmm0
    movsd [r9 + rax + 16], xmm0
    movsd [r9 + rax + 24], xmm0
    movsd [r9 + rax + 32], xmm0
    
.next_face:
    inc r10
    jmp .face_loop
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    leave
    ret
