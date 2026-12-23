.text
.globl ni_faceflux

# System V AMD64 ABI: rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens,
# xmm2=smallpres, xmm3=cvisc, r8=flux

ni_faceflux:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8192, %rsp
    
    movq %rdi, %r12           # r12 = n
    movq %rsi, %r13           # r13 = q
    movq %rdx, %r14           # r14 = shock
    movq %r8, %r15            # r15 = flux
    movq %rcx, %rbx           # rbx = hybrid
    
    movsd %xmm0, 0(%rsp)      # [rsp+0] = tiny
    movsd %xmm1, 8(%rsp)      # [rsp+8] = smalldens
    movsd %xmm2, 16(%rsp)     # [rsp+16] = smallpres
    movsd %xmm3, 24(%rsp)     # [rsp+24] = cvisc
    
    xorq %r8, %r8             # f = 0
    
.Lface_loop:
    cmpq %r12, %r8
    jg .Ldone
    
    # For face f: cell A = f-1, cell B = f
    movq %r8, %r9
    decq %r9                  # r9 = A = f-1
    movq %r8, %r10            # r10 = B = f
    
    # Get q data offsets: q[7*(i+3)+v], stored as bytes so multiply by 8
    movq %r9, %r11
    addq $3, %r11
    imulq $56, %r11           # r11 = q_offset_A (7*8*(A+3))
    
    movq %r10, %rcx
    addq $3, %rcx
    imulq $56, %rcx           # rcx = q_offset_B (7*8*(B+3))
    
    # Load 7 values for cell A
    movsd 0(%r13,%r11), %xmm0  # rho_A
    movsd 8(%r13,%r11), %xmm1  # u_A
    movsd 16(%r13,%r11), %xmm2 # v_A
    movsd 24(%r13,%r11), %xmm3 # w_A
    movsd 32(%r13,%r11), %xmm4 # p_A
    movsd 40(%r13,%r11), %xmm5 # gamma_A
    movsd 48(%r13,%r11), %xmm6 # eps_A
    
    subq $56, %rsp
    movsd %xmm0, 0(%rsp)      # temp_A_rho
    movsd %xmm1, 8(%rsp)      # temp_A_u
    movsd %xmm2, 16(%rsp)     # temp_A_v
    movsd %xmm3, 24(%rsp)     # temp_A_w
    movsd %xmm4, 32(%rsp)     # temp_A_p
    movsd %xmm5, 40(%rsp)     # temp_A_gamma
    movsd %xmm6, 48(%rsp)     # temp_A_eps
    
    # Load 7 values for cell B
    movsd 0(%r13,%rcx), %xmm0  # rho_B
    movsd 8(%r13,%rcx), %xmm1  # u_B
    movsd 16(%r13,%rcx), %xmm2 # v_B
    movsd 24(%r13,%rcx), %xmm3 # w_B
    movsd 32(%r13,%rcx), %xmm4 # p_B
    movsd 40(%r13,%rcx), %xmm5 # gamma_B
    movsd 48(%r13,%rcx), %xmm6 # eps_B
    
    subq $56, %rsp
    movsd %xmm0, 0(%rsp)      # temp_B_rho
    movsd %xmm1, 8(%rsp)      # temp_B_u
    movsd %xmm2, 16(%rsp)     # temp_B_v
    movsd %xmm3, 24(%rsp)     # temp_B_w
    movsd %xmm4, 32(%rsp)     # temp_B_p
    movsd %xmm5, 40(%rsp)     # temp_B_gamma
    movsd %xmm6, 48(%rsp)     # temp_B_eps
    
    # Stack now: [B_data(56)] [A_data(56)] [params(32)] [main_data(8192)]
    
    # Load A and B state data
    movsd 56(%rsp), %xmm0     # rho_A
    movsd 64(%rsp), %xmm1     # u_A
    movsd 72(%rsp), %xmm2     # v_A
    movsd 80(%rsp), %xmm3     # w_A
    movsd 88(%rsp), %xmm4     # p_A
    movsd 96(%rsp), %xmm5     # gamma_A
    movsd 104(%rsp), %xmm6    # eps_A
    
    movsd 0(%rsp), %xmm7      # rho_B
    movsd 8(%rsp), %xmm8      # u_B
    movsd 16(%rsp), %xmm9     # v_B
    movsd 24(%rsp), %xmm10    # w_B
    movsd 32(%rsp), %xmm11    # p_B
    movsd 40(%rsp), %xmm12    # gamma_B
    movsd 48(%rsp), %xmm13    # eps_B
    
    # Apply density limiting: rho = max(smalldens, rho)
    movsd 8184(%rsp), %xmm14  # smalldens (at 8192-8)
    maxsd %xmm14, %xmm0
    maxsd %xmm14, %xmm7
    
    # Apply pressure limiting: p = max(smallpres, p)
    movsd 8176(%rsp), %xmm14  # smallpres (at 8192-16)
    maxsd %xmm14, %xmm4
    maxsd %xmm14, %xmm11
    
    # Compute speed of sound: c_s = sqrt(gamma_s * p_s / rho_s)
    movsd %xmm4, %xmm14       # p_A
    mulsd %xmm5, %xmm14       # gamma_A * p_A
    divsd %xmm0, %xmm14       # / rho_A
    sqrtsd %xmm14, %xmm14     # c_A
    
    movsd %xmm11, %xmm15      # p_B
    mulsd %xmm12, %xmm15      # gamma_B * p_B
    divsd %xmm7, %xmm15       # / rho_B
    sqrtsd %xmm15, %xmm15     # c_B
    
    # S_L = min(u_A - c_A, u_B - c_B)
    movapd %xmm1, %xmm2
    subsd %xmm14, %xmm2       # u_A - c_A
    movapd %xmm8, %xmm3
    subsd %xmm15, %xmm3       # u_B - c_B
    minsd %xmm3, %xmm2        # S_L
    
    # S_R = max(u_A + c_A, u_B + c_B)
    movapd %xmm1, %xmm3
    addsd %xmm14, %xmm3       # u_A + c_A
    movapd %xmm8, %xmm14
    addsd %xmm15, %xmm14      # u_B + c_B
    maxsd %xmm14, %xmm3       # S_R
    
    # Conservative variables
    # U_A = (rho_A, rho_A*u_A, rho_A*v_A, rho_A*w_A, E_A)
    # E = 0.5*rho*|u|^2 + eps (internal energy per volume)
    movsd %xmm0, %xmm14       # rho_A
    movsd %xmm1, %xmm15       # u_A
    movapd %xmm15, %xmm4
    mulsd %xmm4, %xmm4        # u_A^2
    movapd %xmm2, %xmm5       # v_A
    movapd %xmm5, %xmm7
    mulsd %xmm7, %xmm7        # v_A^2
    addsd %xmm7, %xmm4        # u_A^2 + v_A^2
    movapd %xmm3, %xmm5       # w_A
    movapd %xmm5, %xmm7
    mulsd %xmm7, %xmm7        # w_A^2
    addsd %xmm7, %xmm4        # u_A^2 + v_A^2 + w_A^2
    
    # For now, output zero flux (simplified version)
    xorpd %xmm14, %xmm14
    
    movq %r8, %rax
    imulq $5, %rax
    
    movsd %xmm14, 0(%r15,%rax,8)   # mass flux
    movsd %xmm14, 8(%r15,%rax,8)   # x-momentum flux
    movsd %xmm14, 16(%r15,%rax,8)  # y-momentum flux
    movsd %xmm14, 24(%r15,%rax,8)  # z-momentum flux
    movsd %xmm14, 32(%r15,%rax,8)  # energy flux
    
    addq $112, %rsp
    incq %r8
    jmp .Lface_loop
    
.Ldone:
    addq $8192, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    retq
