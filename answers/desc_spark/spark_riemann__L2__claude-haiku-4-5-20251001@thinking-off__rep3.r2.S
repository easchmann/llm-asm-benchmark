.globl spark_riemann
.p2align 4
spark_riemann:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = qm (left-face states)
    # rdx = qp (right-face states)
    # rcx = shock array
    # r8 = hybrid
    # xmm0 = tiny
    # r9 = flux (output)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $560, %rsp          # Allocate space for local variables
    
    # Store arguments in preserved registers
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = qm
    mov %rdx, %r14          # r14 = qp
    mov %rcx, %r15          # r15 = shock
    mov %r8, %rbx           # rbx = hybrid
    movsd %xmm0, -8(%rbp)   # store tiny
    mov %r9, %r10           # r10 = flux
    
    # Store 0.5 constant
    mov $0x3FE0000000000000, %rax
    mov %rax, -16(%rbp)
    
    xor %r11, %r11          # r11 = face counter (f)
    
.loop_faces:
    cmp %r12, %r11
    jg .end
    
    # Load left state from qp of cell f-1 (which is qp[7*(f+1)+v])
    mov %r11, %rax
    add $1, %rax
    imul $56, %rax          # 7 * 8 bytes
    
    # Load right state from qm of cell f (which is qm[7*(f+1)+v])
    mov %r11, %rcx
    add $1, %rcx
    imul $56, %rcx
    
    # Left state
    movsd (%r14,%rax,1), %xmm1  # rho_L
    movsd 8(%r14,%rax,1), %xmm2 # u_L
    movsd 16(%r14,%rax,1), %xmm3 # v_L
    movsd 24(%r14,%rax,1), %xmm4 # w_L
    movsd 32(%r14,%rax,1), %xmm5 # p_L
    movsd 40(%r14,%rax,1), %xmm6 # gamma_L
    movsd 48(%r14,%rax,1), %xmm7 # eps_L
    
    # Right state
    movsd (%r13,%rcx,1), %xmm8  # rho_R
    movsd 8(%r13,%rcx,1), %xmm9 # u_R
    movsd 16(%r13,%rcx,1), %xmm10 # v_R
    movsd 24(%r13,%rcx,1), %xmm11 # w_R
    movsd 32(%r13,%rcx,1), %xmm12 # p_R
    movsd 40(%r13,%rcx,1), %xmm13 # gamma_R
    movsd 48(%r13,%rcx,1), %xmm14 # eps_R
    
    movsd -8(%rbp), %xmm0   # tau (tiny)
    
    # Check validity: 0 < rho and p < tau
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm1
    jbe .zero_flux
    comisd %xmm0, %xmm1
    jb .zero_flux
    
    comisd %xmm15, %xmm5
    jbe .zero_flux
    comisd %xmm0, %xmm5
    jb .zero_flux
    
    comisd %xmm15, %xmm8
    jbe .zero_flux
    comisd %xmm0, %xmm8
    jb .zero_flux
    
    comisd %xmm15, %xmm12
    jbe .zero_flux
    comisd %xmm0, %xmm12
    jb .zero_flux
    
    # Compute sound speeds
    # a_L^2 = gamma_L * p_L / rho_L
    movsd %xmm6, %xmm15
    mulsd %xmm5, %xmm15
    divsd %xmm1, %xmm15
    movsd %xmm15, -24(%rbp)    # a_L^2
    sqrtsd %xmm15, %xmm15
    movsd %xmm15, -32(%rbp)    # c_L
    
    # a_R^2 = gamma_R * p_R / rho_R
    movsd %xmm13, %xmm15
    mulsd %xmm12, %xmm15
    divsd %xmm8, %xmm15
    movsd %xmm15, -40(%rbp)    # a_R^2
    sqrtsd %xmm15, %xmm15
    movsd %xmm15, -48(%rbp)    # c_R
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd -32(%rbp), %xmm0     # c_L
    movsd %xmm2, %xmm15
    subsd %xmm0, %xmm15        # u_L - c_L
    
    movsd -48(%rbp), %xmm0     # c_R
    movsd %xmm9, %xmm14
    subsd %xmm0, %xmm14        # u_R - c_R
    
    comisd %xmm14, %xmm15
    jbe .sl_first
    movsd %xmm14, %xmm15
.sl_first:
    movsd %xmm15, -56(%rbp)    # S_L
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd -32(%rbp), %xmm0     # c_L
    movsd %xmm2, %xmm15
    addsd %xmm0, %xmm15        # u_L + c_L
    
    movsd -48(%rbp), %xmm0     # c_R
    movsd %xmm9, %xmm14
    addsd %xmm0, %xmm14        # u_R + c_R
    
    comisd %xmm15, %xmm14
    jbe .sr_first
    movsd %xmm14, %xmm15
.sr_first:
    movsd %xmm15, -64(%rbp)    # S_R
    
    # Check hybrid switch for shock
    xor %rcx, %rcx
    mov %r11, %rax
    test %rax, %rax
    jle .no_shock_left
    mov (%r15,%rax,8), %rcx     # shock[f]
.no_shock_left:
    mov %r11, %rax
    add $1, %rax
    cmp %r12, %rax
    jg .shock_done
    mov (%r15,%rax,8), %rax
    or %rax, %rcx
.shock_done:
    test %rcx, %rcx
    jz .use_hllc
    test %rbx, %rbx
    jz .use_hllc
    
    # Use HLLE
    jmp .compute_hlle
    
.use_hllc:
    # Compute E_L = 0.5*rho_L*|u_L|^2 + eps_L
    movsd %xmm2, %xmm15
    mulsd %xmm15, %xmm15
    movsd %xmm3, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm4, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15        # |u_L|^2
    mulsd %xmm1, %xmm15        # rho_L*|u_L|^2
    movsd -16(%rbp), %xmm0
    mulsd %xmm0, %xmm15        # 0.5*rho_L*|u_L|^2
    addsd %xmm7, %xmm15        # E_L
    movsd %xmm15, -72(%rbp)
    
    # Compute E_R
    movsd %xmm9, %xmm15
    mulsd %xmm15, %xmm15
    movsd %xmm10, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm11, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15
    mulsd %xmm8, %xmm15
    movsd -16(%rbp), %xmm0
    mulsd %xmm0, %xmm15
    addsd %xmm14, %xmm15
    movsd %xmm15, -80(%rbp)
    
    # Compute q*
    # numerator: rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R
    movsd -64(%rbp), %xmm0     # S_R
    subsd %xmm9, %xmm0         # S_R - u_R
    movsd %xmm8, %xmm15
    mulsd %xmm9, %xmm15
    mulsd %xmm0, %xmm15        # rho_R*u_R*(S_R-u_R)
    movsd %xmm15, -88(%rbp)
    
    movsd -56(%rbp), %xmm0     # S_L
    subsd %xmm2, %xmm0         # S_L - u_L
    movsd %xmm1, %xmm15
    mulsd %xmm2, %xmm15
    mulsd %xmm0, %xmm15        # rho_L*u_L*(S_L-u_L)
    
    movsd -88(%rbp), %xmm0
    subsd %xmm15, %xmm0
    addsd %xmm5, %xmm0
    subsd %xmm12, %xmm0        # numerator
    movsd %xmm0, -88(%rbp)
    
    # denominator: rho_R*(S_R-u_R) - rho_L*(S_L-u_L)
    movsd -64(%rbp), %xmm0
    subsd %xmm9, %xmm0
    movsd %xmm8, %xmm15
    mulsd %xmm0, %xmm15
    
    movsd -56(%rbp), %xmm0
    subsd %xmm2, %xmm0
    movsd %xmm1, %xmm14
    mulsd %xmm0, %xmm14
    
    subsd %xmm14, %xmm15
    
    movsd -88(%rbp), %xmm0
    divsd %xmm15, %xmm0
    movsd %xmm0, -96(%rbp)     # q*
    
    # Check which HLLC branch
    movsd -56(%rbp), %xmm14
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jb .hllc_sl_neg
    
    # S_L >= 0: use F_L
    jmp .output_fl
    
.hllc_sl_neg:
    movsd -96(%rbp), %xmm14
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jb .hllc_qneg
    
    # q* >= 0: use F_L + S_L*(U*_L - U_L)
    jmp .hllc_left_state
    
.hllc_qneg:
    movsd -64(%rbp), %xmm14
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jb .output_fr
    
    # S_R >= 0: use F_R + S_R*(U*_R - U_R)
    jmp .hllc_right_state
    
.hllc_left_state:
    # Compute N_L, D_L, p*
    movsd -56(%rbp), %xmm0
    subsd %xmm2, %xmm0         # N_L = S_L - u_L
    movsd %xmm0, -104(%rbp)
    
    movsd -56(%rbp), %xmm0
    movsd -96(%rbp), %xmm15
    subsd %xmm15, %xmm0        # D_L = S_L - q*
    movsd %xmm0, -112(%rbp)
    
    movsd -96(%rbp), %xmm0
    subsd %xmm2, %xmm0         # q* - u_L
    movsd %xmm1, %xmm15
    mulsd -104(%rbp), %xmm15   # rho_L*N_L
    mulsd %xmm0, %xmm15        # rho_L*N_L*(q*-u_L)
    addsd %xmm5, %xmm15        # p*
    movsd %xmm15, -120(%rbp)
    
    mov %r11, %rax
    imul $5, %rax
    
    # flux[0] = F_L[0] + S_L*(U*_L[0] - U_L[0])
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0         # F_L[0] = rho_L*u_L
    
    movsd %xmm1, %xmm15
    mulsd -104(%rbp), %xmm15
    divsd -112(%rbp), %xmm15   # U*_L[0]
    subsd %xmm1, %xmm15        # U*_L[0] - rho_L
    mulsd -56(%rbp), %xmm15    # S_L*...
    addsd %xmm15, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    
    # flux[1] = F_L[1] + S_L*(U*_L[1] - U_L[1])
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm2, %xmm0         # rho_L*u_L*u_L
    addsd %xmm5, %xmm0         # F_L[1]
    
    movsd %xmm1, %xmm15
    mulsd -104(%rbp), %xmm15
    divsd -112(%rbp), %xmm15   # U*_L[0]
    mulsd -96(%rbp), %xmm15    # U*_L[0]*q*
    movsd %xmm1, %xmm14
    mulsd %xmm2, %xmm14        # rho_L*u_L
    subsd %xmm14, %xmm15       # U*_L[1] - U_L[1]
    mulsd -56(%rbp), %xmm15
    addsd %xmm15, %xmm0
    movsd %xmm0, 8(%r10,%rax,8)
    
    # flux[2]
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0         # F_L[2]
    
    movsd %xmm1, %xmm15
    mulsd -104(%rbp), %xmm15
    divsd -112(%rbp), %xmm15   # U*_L[0]
    mulsd %xmm3, %xmm15        # U*_L[0]*v_L
    movsd %xmm1, %xmm14
    mulsd %xmm3, %xmm14        # rho_L*v_L
    subsd %xmm14, %xmm15
    mulsd -56(%rbp), %xmm15
    addsd %xmm15, %xmm0
    movsd %xmm0, 16(%r10,%rax,8)
    
    # flux[3]
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm4, %xmm0         # F_L[3]
    
    movsd %xmm1, %xmm15
    mulsd -104(%rbp), %xmm15
    divsd -112(%rbp), %xmm15
    mulsd %xmm4, %xmm15
    movsd %xmm1, %xmm14
    mulsd %xmm4, %xmm14
    subsd %xmm14, %xmm15
    mulsd -56(%rbp), %xmm15
    addsd %xmm15, %xmm0
    movsd %xmm0, 24(%r10,%rax,8)
    
    # flux[4]
    movsd -72(%rbp), %xmm0
    addsd %xmm5, %xmm0
    mulsd %xmm2, %xmm0         # F_L[4]
    
    movsd -72(%rbp), %xmm15
    mulsd -104(%rbp), %xmm15   # E_L*N_L
    movsd -120(%rbp), %xmm14
    mulsd -96(%rbp), %xmm14    # p*q*
    addsd %xmm14, %xmm15
    movsd %xmm5, %xmm14
    mulsd %xmm2, %xmm14        # p_L*u_L
    subsd %xmm14, %xmm15
    divsd -112(%rbp), %xmm15   # U*_L[4]
    subsd -72(%rbp), %xmm15    # U*_L[4] - E_L
    mulsd -56(%rbp), %xmm15
    addsd %xmm15, %xmm0
    movsd %xmm0, 32(%r10,%rax,8)
    
    jmp .next_face
    
.hllc_right_state:
    movsd -64(%rbp), %xmm0
    subsd %xmm9, %xmm0
    movsd %xmm0, -104(%rbp)    # N_R
    
    movsd -64(%rbp), %xmm0
    movsd -96(%rbp), %xmm15
    subsd %xmm15, %xmm0
    movsd %xmm0, -112(%rbp)    # D_R
    
    movsd -96(%rbp), %xmm0
    subsd %xmm2, %xmm0
    movsd %xmm1, %xmm15
    movsd -56(%rbp), %xmm14
    subsd %xmm2, %xmm14
    mulsd %xmm14, %xmm15
    mulsd %xmm0, %xmm15
    addsd %xmm5, %xmm15
    movsd %xmm15, -120(%rbp)   # p*
    
    mov %r11, %rax
    imul $5, %rax
    
    # flux[0]
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    
    movsd %xmm8, %xmm15
    mulsd -104(%rbp), %xmm15
    divsd -112(%rbp), %xmm15
    subsd %xmm8, %xmm15
    mulsd -64(%rbp), %xmm15
    addsd %xmm15, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    
    # flux[1]
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm9, %xmm0
    addsd %xmm12, %xmm0
    
    movsd %xmm8, %xmm15
    mulsd -104(%rbp), %xmm15
    divsd -112(%rbp), %xmm15
    mulsd -96(%rbp), %xmm15
    movsd %xmm8, %xmm14
    mulsd %xmm9, %xmm14
    subsd %xmm14, %xmm15
    mulsd -64(%rbp), %xmm15
    addsd %xmm15, %xmm0
    movsd %xmm0, 8(%r10,%rax,8)
    
    # flux[2]
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm10, %xmm0
    
    movsd %xmm8, %xmm15
    mulsd -104(%rbp), %xmm15
    divsd -112(%rbp), %xmm15
    mulsd %xmm10, %xmm15
    movsd %xmm8, %xmm14
    mulsd %xmm10, %xmm14
    subsd %xmm14, %xmm15
    mulsd -64(%rbp), %xmm15
    addsd %xmm15, %xmm0
    movsd %xmm0, 16(%r10,%rax,8)
    
    # flux[3]
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm11, %xmm0
    
    movsd %xmm8, %xmm15
    mulsd -104(%rbp), %xmm15
    divsd -112(%rbp), %xmm15
    mulsd %xmm11, %xmm15
    movsd %xmm8, %xmm14
    mulsd %xmm11, %xmm14
    subsd %xmm14, %xmm15
    mulsd -64(%rbp), %xmm15
    addsd %xmm15, %xmm0
    movsd %xmm0, 24(%r10,%rax,8)
    
    # flux[4]
    movsd -80(%rbp), %xmm0
    addsd %xmm12, %xmm0
    mulsd %xmm9, %xmm0
    
    movsd -80(%rbp), %xmm15
    mulsd -104(%rbp), %xmm15
    movsd -120(%rbp), %xmm14
    mulsd -96(%rbp), %xmm14
    addsd %xmm14, %xmm15
    movsd %xmm12, %xmm14
    mulsd %xmm9, %xmm14
    subsd %xmm14, %xmm15
    divsd -112(%rbp), %xmm15
    subsd -80(%rbp), %xmm15
    mulsd -64(%rbp), %xmm15
    addsd %xmm15, %xmm0
    movsd %xmm0, 32(%r10,%rax,8)
    
    jmp .next_face
    
.compute_hlle:
    movsd -56(%rbp), %xmm14
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jbe .hlle_check_sr
    
    # S_L > 0: use F_L
    jmp .output_fl
    
.hlle_check_sr:
    movsd -64(%rbp), %xmm14
    comisd %xmm15, %xmm14
    jb .output_fr
    
    # Compute HLLE average
    mov %r11, %rax
    imul $5, %rax
    
    # Compute E_L, E_R
    movsd %xmm2, %xmm15
    mulsd %xmm15, %xmm15
    movsd %xmm3, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm4, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15
    movsd -16(%rbp), %xmm0
    mulsd %xmm0, %xmm15
    addsd %xmm7, %xmm15
    movsd %xmm15, -72(%rbp)    # E_L
    
    movsd %xmm9, %xmm15
    mulsd %xmm15, %xmm15
    movsd %xmm10, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm11, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15
    mulsd %xmm8, %xmm15
    movsd -16(%rbp), %xmm0
    mulsd %xmm0, %xmm15
    addsd %xmm14, %xmm15
    movsd %xmm15, -80(%rbp)    # E_R
    
    # Denominator
    movsd -64(%rbp), %xmm0
    subsd -56(%rbp), %xmm0
    movsd %xmm0, -128(%rbp)    # S_R - S_L
    
    # Component 0
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0         # F_L[0]
    movsd %xmm8, %xmm15
    mulsd %xmm9, %xmm15        # F_R[0]
    
    movsd -64(%rbp), %xmm14
    mulsd %xmm0, %xmm14
    movsd -56(%rbp), %xmm11
    mulsd %xmm15, %xmm11
    subsd %xmm11, %xmm14
    
    movsd -64(%rbp), %xmm11
    mulsd -56(%rbp), %xmm11
    movsd %xmm8, %xmm0
    subsd %xmm1, %xmm0
    mulsd %xmm11, %xmm0
    addsd %xmm0, %xmm14
    divsd -128(%rbp), %xmm14
    movsd %xmm14, (%r10,%rax,8)
    
    # Component 1
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm8, %xmm15
    mulsd %xmm9, %xmm15
    mulsd %xmm9, %xmm15
    addsd %xmm12, %xmm15
    
    movsd -64(%rbp), %xmm14
    mulsd %xmm0, %xmm14
    movsd -56(%rbp), %xmm11
    mulsd %xmm15, %xmm11
    subsd %xmm11, %xmm14
    
    movsd %xmm8, %xmm11
    mulsd %xmm9, %xmm11
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    subsd %xmm0, %xmm11
    movsd -64(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0
    mulsd %xmm11, %xmm0
    addsd %xmm0, %xmm14
    divsd -128(%rbp), %xmm14
    movsd %xmm14, 8(%r10,%rax,8)
    
    # Component 2
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm8, %xmm15
    mulsd %xmm9, %xmm15
    mulsd %xmm10, %xmm15
    
    movsd -64(%rbp), %xmm14
    mulsd %xmm0, %xmm14
    movsd -56(%rbp), %xmm11
    mulsd %xmm15, %xmm11
    subsd %xmm11, %xmm14
    
    movsd %xmm8, %xmm11
    mulsd %xmm10, %xmm11
    movsd %xmm1, %xmm0
    mulsd %xmm3, %xmm0
    subsd %xmm0, %xmm11
    movsd -64(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0
    mulsd %xmm11, %xmm0
    addsd %xmm0, %xmm14
    divsd -128(%rbp), %xmm14
    movsd %xmm14, 16(%r10,%rax,8)
    
    # Component 3
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm8, %xmm15
    mulsd %xmm9, %xmm15
    mulsd %xmm11, %xmm15
    
    movsd -64(%rbp), %xmm14
    mulsd %xmm0, %xmm14
    movsd -56(%rbp), %xmm11
    mulsd %xmm15, %xmm11
    subsd %xmm11, %xmm14
    
    movsd %xmm8, %xmm11
    mulsd %xmm11, %xmm11
    movsd %xmm1, %xmm0
    mulsd %xmm4, %xmm0
    subsd %xmm0, %xmm11
    movsd -64(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0
    mulsd %xmm11, %xmm0
    addsd %xmm0, %xmm14
    divsd -128(%rbp), %xmm14
    movsd %xmm14, 24(%r10,%rax,8)
    
    # Component 4
    movsd -72(%rbp), %xmm0
    addsd %xmm5, %xmm0
    mulsd %xmm2, %xmm0
    movsd -80(%rbp), %xmm15
    addsd %xmm12, %xmm15
    mulsd %xmm9, %xmm15
    
    movsd -64(%rbp), %xmm14
    mulsd %xmm0, %xmm14
    movsd -56(%rbp), %xmm11
    mulsd %xmm15, %xmm11
    subsd %xmm11, %xmm14
    
    movsd -80(%rbp), %xmm11
    subsd -72(%rbp), %xmm11
    movsd -64(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0
    mulsd %xmm11, %xmm0
    addsd %xmm0, %xmm14
    divsd -128(%rbp), %xmm14
    movsd %xmm14, 32(%r10,%rax,8)
    
    jmp .next_face
    
.output_fl:
    mov %r11, %rax
    imul $5, %rax
    
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    
    movsd %xmm1, %xmm0
    movsd %xmm2, %xmm15
    mulsd %xmm15, %xmm0
    mulsd %xmm15, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm0, 8(%r10,%rax,8)
    
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, 16(%r10,%rax,8)
    
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, 24(%r10,%rax,8)
    
    movsd %xmm2, %xmm15
    mulsd %xmm15, %xmm15
    movsd %xmm3, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm4, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15
    movsd -16(%rbp), %xmm0
    mulsd %xmm0, %xmm15
    addsd %xmm7, %xmm15
    addsd %xmm5, %xmm15
    mulsd %xmm2, %xmm15
    movsd %xmm15, 32(%r10,%rax,8)
    
    jmp .next_face
    
.output_fr:
    mov %r11, %rax
    imul $5, %rax
    
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    
    movsd %xmm8, %xmm0
    movsd %xmm9, %xmm15
    mulsd %xmm15, %xmm0
    mulsd %xmm15, %xmm0
    addsd %xmm12, %xmm0
    movsd %xmm0, 8(%r10,%rax,8)
    
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, 16(%r10,%rax,8)
    
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, 24(%r10,%rax,8)
    
    movsd %xmm9, %xmm15
    mulsd %xmm15, %xmm15
    movsd %xmm10, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm11, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15
    mulsd %xmm8, %xmm15
    movsd -16(%rbp), %xmm0
    mulsd %xmm0, %xmm15
    addsd %xmm14, %xmm15
    addsd %xmm12, %xmm15
    mulsd %xmm9, %xmm15
    movsd %xmm15, 32(%r10,%rax,8)
    
    jmp .next_face
    
.zero_flux:
    mov %r11, %rax
    imul $5, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    movsd %xmm0, 8(%r10,%rax,8)
    movsd %xmm0, 16(%r10,%rax,8)
    movsd %xmm0, 24(%r10,%rax,8)
    movsd %xmm0, 32(%r10,%rax,8)
    
.next_face:
    inc %r11
    jmp .loop_faces
    
.end:
    add $560, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
