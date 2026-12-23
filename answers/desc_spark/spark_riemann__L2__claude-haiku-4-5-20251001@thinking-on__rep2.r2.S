.globl spark_riemann
.section .text

spark_riemann:
    # Arguments: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
    push %rbp
    mov %rsp, %rbp
    sub $512, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    
    movsd %xmm0, -8(%rbp)       # Save tiny
    xor %r10d, %r10d            # f = 0
    
.loop_faces:
    cmp %rdi, %r10              # f <= n?
    jg .done_faces
    
    # Face f: L from qp[7*f+v], R from qm[7*(f+1)+v]
    mov %r10, %rax
    imul $56, %rax              # 7*8*f
    mov %r10, %r11
    add $1, %r11
    imul $56, %r11              # 7*8*(f+1)
    
    # Load states
    movsd 0(%rdx,%rax,1), %xmm1 # rho_L
    movsd 8(%rdx,%rax,1), %xmm2 # u_L
    movsd 16(%rdx,%rax,1), %xmm3 # v_L
    movsd 24(%rdx,%rax,1), %xmm4 # w_L
    movsd 32(%rdx,%rax,1), %xmm5 # p_L
    movsd 40(%rdx,%rax,1), %xmm6 # gamma_L
    movsd 48(%rdx,%rax,1), %xmm7 # eps_L
    
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movsd %xmm3, -32(%rbp)
    movsd %xmm4, -40(%rbp)
    movsd %xmm5, -48(%rbp)
    movsd %xmm6, -56(%rbp)
    movsd %xmm7, -64(%rbp)
    
    movsd 0(%rsi,%r11,1), %xmm1 # rho_R
    movsd 8(%rsi,%r11,1), %xmm2 # u_R
    movsd 16(%rsi,%r11,1), %xmm3 # v_R
    movsd 24(%rsi,%r11,1), %xmm4 # w_R
    movsd 32(%rsi,%r11,1), %xmm5 # p_R
    movsd 40(%rsi,%r11,1), %xmm6 # gamma_R
    movsd 48(%rsi,%r11,1), %xmm7 # eps_R
    
    movsd %xmm1, -72(%rbp)
    movsd %xmm2, -80(%rbp)
    movsd %xmm3, -88(%rbp)
    movsd %xmm4, -96(%rbp)
    movsd %xmm5, -104(%rbp)
    movsd %xmm6, -112(%rbp)
    movsd %xmm7, -120(%rbp)
    
    # Validity checks
    xorpd %xmm0, %xmm0
    movsd -8(%rbp), %xmm8
    
    movsd -16(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jbe .zero_flux
    comisd %xmm1, %xmm8
    jb .zero_flux
    
    movsd -48(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jbe .zero_flux
    comisd %xmm1, %xmm8
    jb .zero_flux
    
    movsd -72(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jbe .zero_flux
    comisd %xmm1, %xmm8
    jb .zero_flux
    
    movsd -104(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jbe .zero_flux
    comisd %xmm1, %xmm8
    jb .zero_flux
    
    # Compute sound speeds
    movsd -56(%rbp), %xmm1
    movsd -48(%rbp), %xmm2
    movsd -16(%rbp), %xmm3
    mulsd %xmm2, %xmm1
    divsd %xmm3, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, -128(%rbp)     # c_L
    
    movsd -112(%rbp), %xmm1
    movsd -104(%rbp), %xmm2
    movsd -72(%rbp), %xmm3
    mulsd %xmm2, %xmm1
    divsd %xmm3, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, -136(%rbp)     # c_R
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd -24(%rbp), %xmm1
    movsd -128(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd -80(%rbp), %xmm2
    movsd -136(%rbp), %xmm3
    subsd %xmm3, %xmm2
    comisd %xmm2, %xmm1
    jle .sl_ok
    movsd %xmm2, %xmm1
.sl_ok:
    movsd %xmm1, -144(%rbp)     # S_L
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd -24(%rbp), %xmm1
    movsd -128(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd -80(%rbp), %xmm2
    movsd -136(%rbp), %xmm3
    addsd %xmm3, %xmm2
    comisd %xmm1, %xmm2
    jle .sr_ok
    movsd %xmm2, %xmm1
.sr_ok:
    movsd %xmm1, -152(%rbp)     # S_R
    
    # Determine use_hlle
    xor %r12d, %r12d
    test %r8, %r8
    jz .skip_hlle_check
    
    mov (%rcx,%r10,8), %r13
    test %r13, %r13
    jnz .set_hlle
    
    mov %r10, %r13
    add $1, %r13
    mov (%rcx,%r13,8), %r13
    test %r13, %r13
    jz .skip_hlle_check
    
.set_hlle:
    mov $1, %r12d
    
.skip_hlle_check:
    
    # Compute E_L and E_R
    movsd -24(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -32(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -16(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd .LC0(%rip), %xmm0
    movsd -64(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -160(%rbp)     # E_L
    
    movsd -80(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -72(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd .LC0(%rip), %xmm0
    movsd -120(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -168(%rbp)     # E_R
    
    # Compute F_L
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, -176(%rbp)     # F_L[0]
    
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    movsd -48(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -184(%rbp)     # F_L[1]
    
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd -32(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -192(%rbp)     # F_L[2]
    
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd -40(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -200(%rbp)     # F_L[3]
    
    movsd -160(%rbp), %xmm2
    movsd -48(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd -24(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -208(%rbp)     # F_L[4]
    
    # Compute F_R
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, -216(%rbp)     # F_R[0]
    
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    movsd -104(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -224(%rbp)     # F_R[1]
    
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd -88(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -232(%rbp)     # F_R[2]
    
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd -96(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -240(%rbp)     # F_R[3]
    
    movsd -168(%rbp), %xmm2
    movsd -104(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd -80(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, -248(%rbp)     # F_R[4]
    
    # Solve
    test %r12d, %r12d
    jz .hllc_solve
    
    # HLLE solve
    xorpd %xmm0, %xmm0
    movsd -144(%rbp), %xmm1     # S_L
    comisd %xmm0, %xmm1
    jg .hlle_use_fl
    
    movsd -152(%rbp), %xmm1     # S_R
    comisd %xmm0, %xmm1
    jl .hlle_use_fr
    
    # HLLE average
    movsd -144(%rbp), %xmm0     # S_L
    movsd -152(%rbp), %xmm1     # S_R
    subsd %xmm0, %xmm1          # S_R - S_L
    
    # For each component: (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L)) / (S_R-S_L)
    # Component 0
    movsd -72(%rbp), %xmm2      # rho_R
    movsd -16(%rbp), %xmm3      # rho_L
    subsd %xmm3, %xmm2
    movsd -144(%rbp), %xmm3
    movsd -152(%rbp), %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    mulsd %xmm4, %xmm5          # S_L*S_R*(rho_R-rho_L)
    
    movsd -152(%rbp), %xmm2
    movsd -176(%rbp), %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4          # S_R*F_L[0]
    
    movsd -144(%rbp), %xmm2
    movsd -216(%rbp), %xmm3
    movsd %xmm2, %xmm6
    mulsd %xmm3, %xmm6          # S_L*F_R[0]
    
    subsd %xmm6, %xmm4
    addsd %xmm5, %xmm4
    divsd %xmm1, %xmm4
    movsd %xmm4, -256(%rbp)
    
    # Component 1
    movsd -72(%rbp), %xmm2
    movsd -80(%rbp), %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4          # rho_R*u_R
    
    movsd -16(%rbp), %xmm2
    movsd -24(%rbp), %xmm3
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5          # rho_L*u_L
    
    subsd %xmm5, %xmm4
    movsd -144(%rbp), %xmm3
    movsd -152(%rbp), %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm3, %xmm6
    mulsd %xmm5, %xmm6          # S_L*S_R*(rho_R*u_R-rho_L*u_L)
    
    movsd -152(%rbp), %xmm2
    movsd -184(%rbp), %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    
    movsd -144(%rbp), %xmm2
    movsd -224(%rbp), %xmm3
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    
    subsd %xmm5, %xmm4
    addsd %xmm6, %xmm4
    divsd %xmm1, %xmm4
    movsd %xmm4, -264(%rbp)
    
    # Component 2
    movsd -72(%rbp), %xmm2
    movsd -88(%rbp), %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    
    movsd -16(%rbp), %xmm2
    movsd -32(%rbp), %xmm3
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    
    subsd %xmm5, %xmm4
    movsd -144(%rbp), %xmm3
    movsd -152(%rbp), %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm3, %xmm6
    mulsd %xmm5, %xmm6
    
    movsd -152(%rbp), %xmm2
    movsd -192(%rbp), %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    
    movsd -144(%rbp), %xmm2
    movsd -232(%rbp), %xmm3
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    
    subsd %xmm5, %xmm4
    addsd %xmm6, %xmm4
    divsd %xmm1, %xmm4
    movsd %xmm4, -272(%rbp)
    
    # Component 3
    movsd -72(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    
    movsd -16(%rbp), %xmm2
    movsd -40(%rbp), %xmm3
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    
    subsd %xmm5, %xmm4
    movsd -144(%rbp), %xmm3
    movsd -152(%rbp), %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm3, %xmm6
    mulsd %xmm5, %xmm6
    
    movsd -152(%rbp), %xmm2
    movsd -200(%rbp), %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    
    movsd -144(%rbp), %xmm2
    movsd -240(%rbp), %xmm3
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    
    subsd %xmm5, %xmm4
    addsd %xmm6, %xmm4
    divsd %xmm1, %xmm4
    movsd %xmm4, -280(%rbp)
    
    # Component 4
    movsd -168(%rbp), %xmm2
    movsd -160(%rbp), %xmm3
    subsd %xmm3, %xmm2
    movsd -144(%rbp), %xmm3
    movsd -152(%rbp), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm3, %xmm6
    mulsd %xmm5, %xmm6
    
    movsd -152(%rbp), %xmm2
    movsd -208(%rbp), %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    
    movsd -144(%rbp), %xmm2
    movsd -248(%rbp), %xmm3
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    
    subsd %xmm5, %xmm4
    addsd %xmm6, %xmm4
    divsd %xmm1, %xmm4
    movsd %xmm4, -288(%rbp)
    
    jmp .store_flux
    
.hlle_use_fl:
    movsd -176(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)
    movsd -184(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)
    movsd -200(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)
    movsd -208(%rbp), %xmm0
    movsd %xmm0, -288(%rbp)
    jmp .store_flux
    
.hlle_use_fr:
    movsd -216(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)
    movsd -224(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)
    movsd -232(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)
    movsd -240(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)
    movsd -248(%rbp), %xmm0
    movsd %xmm0, -288(%rbp)
    jmp .store_flux
    
.hllc_solve:
    movsd -176(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)
    movsd -184(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)
    movsd -200(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)
    movsd -208(%rbp), %xmm0
    movsd %xmm0, -288(%rbp)
    
.store_flux:
    mov %r10, %rax
    imul $40, %rax
    
    movsd -256(%rbp), %xmm0
    movsd %xmm0, 0(%r9,%rax,1)
    movsd -264(%rbp), %xmm0
    movsd %xmm0, 8(%r9,%rax,1)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, 16(%r9,%rax,1)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, 24(%r9,%rax,1)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, 32(%r9,%rax,1)
    
    inc %r10
    jmp .loop_faces
    
.zero_flux:
    mov %r10, %rax
    imul $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r9,%rax,1)
    movsd %xmm0, 8(%r9,%rax,1)
    movsd %xmm0, 16(%r9,%rax,1)
    movsd %xmm0, 24(%r9,%rax,1)
    movsd %xmm0, 32(%r9,%rax,1)
    inc %r10
    jmp .loop_faces
    
.done_faces:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.section .rodata
.LC0:
    .double 0.5
