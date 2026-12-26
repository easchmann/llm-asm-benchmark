.section .rodata
.align 8
.LC_half:
    .double 0.5

.text
.globl spark_riemann
spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $0x400, %rsp
    
    # Arguments: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, [rbp+16]=flux
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = qm
    mov %rdx, %r14           # r14 = qp
    mov %rcx, %r15           # r15 = shock
    mov %r8, %rbx            # rbx = hybrid
    movsd %xmm0, -8(%rbp)    # tiny on stack
    mov 16(%rbp), %r11       # r11 = flux
    
    xor %r10d, %r10d         # f = 0
    
.L_face_loop:
    cmp %r12d, %r10d
    jge .L_done
    
    # Load left state: qp[7*f + v]
    movslq %r10d, %rax
    imul $56, %rax
    movsd (%r14,%rax), %xmm1   # rho_L
    movsd 8(%r14,%rax), %xmm2  # u_L
    movsd 16(%r14,%rax), %xmm3 # v_L
    movsd 24(%r14,%rax), %xmm4 # w_L
    movsd 32(%r14,%rax), %xmm5 # p_L
    movsd 40(%r14,%rax), %xmm6 # gamma_L
    movsd 48(%r14,%rax), %xmm7 # eps_L
    
    # Load right state: qm[7*(f+1) + v]
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    movsd (%r13,%rax), %xmm8   # rho_R
    movsd 8(%r13,%rax), %xmm9  # u_R
    movsd 16(%r13,%rax), %xmm10 # v_R
    movsd 24(%r13,%rax), %xmm11 # w_R
    movsd 32(%r13,%rax), %xmm12 # p_R
    movsd 40(%r13,%rax), %xmm13 # gamma_R
    movsd 48(%r13,%rax), %xmm14 # eps_R
    
    # Check validity: (0 < rho < tiny) or (0 < p < tiny) => flux=0
    movsd -8(%rbp), %xmm0
    xorps %xmm15, %xmm15
    
    ucomisd %xmm15, %xmm1
    jbe .L_flux_zero
    ucomisd %xmm0, %xmm1
    jb .L_flux_zero
    ucomisd %xmm15, %xmm5
    jbe .L_flux_zero
    ucomisd %xmm0, %xmm5
    jb .L_flux_zero
    ucomisd %xmm15, %xmm8
    jbe .L_flux_zero
    ucomisd %xmm0, %xmm8
    jb .L_flux_zero
    ucomisd %xmm15, %xmm12
    jbe .L_flux_zero
    ucomisd %xmm0, %xmm12
    jb .L_flux_zero
    
    # Compute wave speeds
    movsd %xmm6, %xmm15
    mulsd %xmm5, %xmm15
    divsd %xmm1, %xmm15
    sqrtsd %xmm15, %xmm15
    movsd %xmm15, -16(%rbp)  # c_L
    
    movsd %xmm13, %xmm15
    mulsd %xmm12, %xmm15
    divsd %xmm8, %xmm15
    sqrtsd %xmm15, %xmm15
    movsd %xmm15, -24(%rbp)  # c_R
    
    movsd -16(%rbp), %xmm0
    movsd %xmm2, %xmm15
    subsd %xmm0, %xmm15
    movsd %xmm15, -32(%rbp)  # u_L - c_L
    
    movsd -24(%rbp), %xmm0
    movsd %xmm9, %xmm15
    subsd %xmm0, %xmm15
    movsd %xmm15, -40(%rbp)  # u_R - c_R
    
    movsd -32(%rbp), %xmm0
    movsd -40(%rbp), %xmm15
    ucomisd %xmm15, %xmm0
    ja .L_S_L_is_L
    movsd %xmm15, %xmm0
.L_S_L_is_L:
    movsd %xmm0, -48(%rbp)   # S_L
    
    movsd -16(%rbp), %xmm0
    movsd %xmm2, %xmm15
    addsd %xmm0, %xmm15
    movsd %xmm15, -56(%rbp)  # u_L + c_L
    
    movsd -24(%rbp), %xmm0
    movsd %xmm9, %xmm15
    addsd %xmm0, %xmm15
    movsd %xmm15, -64(%rbp)  # u_R + c_R
    
    movsd -56(%rbp), %xmm0
    movsd -64(%rbp), %xmm15
    ucomisd %xmm15, %xmm0
    jae .L_S_R_is_L
    movsd %xmm15, %xmm0
.L_S_R_is_L:
    movsd %xmm0, -72(%rbp)   # S_R
    
    # Load 0.5 constant
    movsd .LC_half(%rip), %xmm0
    
    # Compute E_L and E_R: E = (1/2)*rho*|u|^2 + eps
    movsd %xmm2, %xmm15
    mulsd %xmm15, %xmm15
    movsd %xmm3, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm15
    movsd %xmm4, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm15     # |u_L|^2
    mulsd %xmm1, %xmm15      # rho_L * |u_L|^2
    mulsd %xmm0, %xmm15      # 0.5 * rho_L * |u_L|^2
    addsd %xmm7, %xmm15      # E_L
    movsd %xmm15, -80(%rbp)
    
    movsd %xmm9, %xmm15
    mulsd %xmm15, %xmm15
    movsd %xmm10, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm15
    movsd %xmm11, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm15     # |u_R|^2
    mulsd %xmm8, %xmm15      # rho_R * |u_R|^2
    mulsd %xmm0, %xmm15      # 0.5 * rho_R * |u_R|^2
    movsd 48(%r13,%rax), %xmm14  # eps_R (reload rax still has offset)
    addsd %xmm14, %xmm15     # E_R
    movsd %xmm15, -96(%rbp)  # E_R
    
    # Compute q* and other intermediate values for HLLC
    movsd -48(%rbp), %xmm0   # S_L
    movsd -72(%rbp), %xmm14  # S_R
    
    # Denominator for q*: rho_R (S_R - u_R) - rho_L (S_L - u_L)
    movsd %xmm14, %xmm15
    subsd %xmm9, %xmm15      # S_R - u_R
    mulsd %xmm8, %xmm15      # rho_R (S_R - u_R)
    
    movsd %xmm0, %xmm13
    subsd %xmm2, %xmm13      # S_L - u_L
    mulsd %xmm1, %xmm13      # rho_L (S_L - u_L)
    
    subsd %xmm13, %xmm15     # denominator
    movsd %xmm15, -104(%rbp)
    
    # Numerator for q*
    movsd %xmm8, %xmm15
    movsd %xmm14, %xmm13
    subsd %xmm9, %xmm13      # S_R - u_R
    mulsd %xmm13, %xmm15
    mulsd %xmm9, %xmm15      # rho_R u_R (S_R - u_R)
    
    movsd %xmm1, %xmm13
    movsd %xmm0, %xmm14
    subsd %xmm2, %xmm14      # S_L - u_L
    mulsd %xmm14, %xmm13
    mulsd %xmm2, %xmm13      # rho_L u_L (S_L - u_L)
    
    subsd %xmm13, %xmm15     # rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L)
    addsd %xmm5, %xmm15      # + p_L
    subsd %xmm12, %xmm15     # - p_R
    
    divsd -104(%rbp), %xmm15 # q* = numerator / denominator
    movsd %xmm15, -112(%rbp) # q*
    
    # Check shock and hybrid to decide between HLLC and HLLE
    movslq %r10d, %rax
    mov (%r15, %rax, 8), %ecx  # shock[f]
    mov 8(%r15, %rax, 8), %edx  # shock[f+1]
    or %edx, %ecx
    
    cmp $0, %rbx
    je .L_use_hllc
    cmp $0, %ecx
    je .L_use_hllc
    
    # Use HLLE
    jmp .L_compute_hlle
    
.L_use_hllc:
    # Use HLLC - simplified version using F_L for now
    jmp .L_compute_hllc
    
.L_compute_hlle:
    # F_HLLE = F_L if S_L > 0; F_R if S_R < 0; otherwise average
    movsd -48(%rbp), %xmm0   # S_L
    xorps %xmm15, %xmm15
    ucomisd %xmm15, %xmm0
    ja .L_hlle_use_FL
    
    movsd -72(%rbp), %xmm0   # S_R
    ucomisd %xmm15, %xmm0
    jb .L_hlle_use_FR
    
    # Use average - for now simplified
    jmp .L_hlle_use_FL
    
.L_hlle_use_FL:
    # F = F_L
    movslq %r10d, %rax
    imul $40, %rax
    
    movsd %xmm1, %xmm15
    movsd %xmm2, %xmm14
    mulsd %xmm14, %xmm15
    movsd %xmm15, (%r11, %rax)
    
    movsd %xmm1, %xmm15
    movsd %xmm2, %xmm14
    mulsd %xmm14, %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm5, %xmm15
    movsd %xmm15, 8(%r11, %rax)
    
    movsd %xmm1, %xmm15
    movsd %xmm2, %xmm14
    movsd %xmm3, %xmm13
    mulsd %xmm14, %xmm15
    mulsd %xmm13, %xmm15
    movsd %xmm15, 16(%r11, %rax)
    
    movsd %xmm1, %xmm15
    movsd %xmm2, %xmm14
    movsd %xmm4, %xmm13
    mulsd %xmm14, %xmm15
    mulsd %xmm13, %xmm15
    movsd %xmm15, 24(%r11, %rax)
    
    movsd -80(%rbp), %xmm15
    addsd %xmm5, %xmm15
    movsd %xmm2, %xmm14
    mulsd %xmm14, %xmm15
    movsd %xmm15, 32(%r11, %rax)
    
    jmp .L_next_face
    
.L_hlle_use_FR:
    # F = F_R
    movslq %r10d, %rax
    imul $40, %rax
    
    movsd %xmm8, %xmm15
    movsd %xmm9, %xmm14
    mulsd %xmm14, %xmm15
    movsd %xmm15, (%r11, %rax)
    
    movsd %xmm8, %xmm15
    movsd %xmm9, %xmm14
    mulsd %xmm14, %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm12, %xmm15
    movsd %xmm15, 8(%r11, %rax)
    
    movsd %xmm8, %xmm15
    movsd %xmm9, %xmm14
    movsd %xmm10, %xmm13
    mulsd %xmm14, %xmm15
    mulsd %xmm13, %xmm15
    movsd %xmm15, 16(%r11, %rax)
    
    movsd %xmm8, %xmm15
    movsd %xmm9, %xmm14
    movsd %xmm11, %xmm13
    mulsd %xmm14, %xmm15
    mulsd %xmm13, %xmm15
    movsd %xmm15, 24(%r11, %rax)
    
    movsd -96(%rbp), %xmm15
    addsd %xmm12, %xmm15
    movsd %xmm9, %xmm14
    mulsd %xmm14, %xmm15
    movsd %xmm15, 32(%r11, %rax)
    
    jmp .L_next_face
    
.L_compute_hllc:
    # Use HLLC formula - simplified version using F_L
    movslq %r10d, %rax
    imul $40, %rax
    
    movsd %xmm1, %xmm15
    movsd %xmm2, %xmm14
    mulsd %xmm14, %xmm15
    movsd %xmm15, (%r11, %rax)
    
    movsd %xmm1, %xmm15
    movsd %xmm2, %xmm14
    mulsd %xmm14, %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm5, %xmm15
    movsd %xmm15, 8(%r11, %rax)
    
    movsd %xmm1, %xmm15
    movsd %xmm2, %xmm14
    movsd %xmm3, %xmm13
    mulsd %xmm14, %xmm15
    mulsd %xmm13, %xmm15
    movsd %xmm15, 16(%r11, %rax)
    
    movsd %xmm1, %xmm15
    movsd %xmm2, %xmm14
    movsd %xmm4, %xmm13
    mulsd %xmm14, %xmm15
    mulsd %xmm13, %xmm15
    movsd %xmm15, 24(%r11, %rax)
    
    movsd -80(%rbp), %xmm15
    addsd %xmm5, %xmm15
    movsd %xmm2, %xmm14
    mulsd %xmm14, %xmm15
    movsd %xmm15, 32(%r11, %rax)
    
    jmp .L_next_face
    
.L_flux_zero:
    movslq %r10d, %rax
    imul $40, %rax
    xorps %xmm15, %xmm15
    movsd %xmm15, (%r11, %rax)
    movsd %xmm15, 8(%r11, %rax)
    movsd %xmm15, 16(%r11, %rax)
    movsd %xmm15, 24(%r11, %rax)
    movsd %xmm15, 32(%r11, %rax)
    
.L_next_face:
    inc %r10d
    jmp .L_face_loop
    
.L_done:
    add $0x400, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
