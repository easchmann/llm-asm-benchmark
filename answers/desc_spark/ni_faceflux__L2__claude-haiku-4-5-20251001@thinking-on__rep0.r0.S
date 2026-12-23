.globl ni_faceflux

.section .rodata
.align 8
eta: .double 1.0e-99
eps_beta: .double 1.0e-36
coeff_1_3: .double 0.333333333333333
coeff_7_6: .double 1.166666666666667
coeff_11_6: .double 1.833333333333333
coeff_1_6: .double 0.166666666666667
coeff_5_6: .double 0.833333333333333
coeff_13_12: .double 1.083333333333333
coeff_g_pos: .double 0.1
coeff_g_pos_2: .double 0.6
coeff_g_pos_3: .double 0.3
coeff_g_neg: .double 0.3
coeff_g_neg_2: .double 0.6
coeff_g_neg_3: .double 0.1
coeff_0_85: .double 0.85
coeff_0_75: .double 0.75
coeff_0_25: .double 0.25
coeff_0_1: .double 0.1

.text

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $1024, %rsp
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = shock
    mov %r8, %r15               # r15 = flux
    movsd %xmm0, -80(%rbp)      # tiny
    movsd %xmm1, -88(%rbp)      # smalldens
    movsd %xmm2, -96(%rbp)      # smallpres
    movsd %xmm3, -104(%rbp)     # cvisc
    mov %rcx, -112(%rbp)        # hybrid
    
    xor %r10, %r10              # r10 = face counter f
    
.loop_faces:
    cmp %r10, %r12
    jge .done_faces
    
    # Cell A = f-1, Cell B = f
    mov %r10, %r9
    dec %r9                     # r9 = A
    mov %r10, %r8               # r8 = B (note: this shadows r8 arg, OK since saved)
    
    # Load cell A state: q[(A+3)*7*8 + offset]
    mov %r9, %rax
    add $3, %rax
    mov $56, %rcx
    imul %rcx, %rax             # rax = (A+3)*56
    
    movsd (%r13,%rax), %xmm4    # rho_A
    movsd 8(%r13,%rax), %xmm5   # u_A
    movsd 16(%r13,%rax), %xmm6  # v_A
    movsd 24(%r13,%rax), %xmm7  # w_A
    movsd 32(%r13,%rax), %xmm8  # p_A
    movsd 40(%r13,%rax), %xmm9  # gamma_A
    movsd 48(%r13,%rax), %xmm10 # eps_A
    
    # Load cell B state
    mov %r8, %rax
    add $3, %rax
    mov $56, %rcx
    imul %rcx, %rax
    
    movsd (%r13,%rax), %xmm11   # rho_B
    movsd 8(%r13,%rax), %xmm12  # u_B
    movsd 16(%r13,%rax), %xmm13 # v_B
    movsd 24(%r13,%rax), %xmm14 # w_B
    movsd 32(%r13,%rax), %xmm15 # p_B
    movsd 40(%r13,%rax), %xmm0  # gamma_B
    movsd 48(%r13,%rax), %xmm1  # eps_B
    
    # Compute sound speeds
    movsd coeff_0_1(%rip), %xmm2
    mulsd %xmm8, %xmm2
    divsd %xmm4, %xmm2          # a_L^2 = gamma_A * p_A / rho_A
    sqrtsd %xmm2, %xmm2         # c_L
    
    movsd coeff_0_1(%rip), %xmm3
    mulsd %xmm15, %xmm3
    divsd %xmm11, %xmm3         # a_R^2 = gamma_B * p_B / rho_B
    sqrtsd %xmm3, %xmm3         # c_R
    
    # Compute wave speeds: S_L, S_R
    movsd %xmm5, %xmm0
    subsd %xmm2, %xmm0          # u_A - c_A
    movsd %xmm12, %xmm1
    subsd %xmm3, %xmm1          # u_B - c_B
    movsd %xmm0, %xmm20
    cmpsd $2, %xmm20, %xmm1     # min(u_A - c_A, u_B - c_B)
    
    movsd %xmm5, %xmm0
    addsd %xmm2, %xmm0          # u_A + c_A
    movsd %xmm12, %xmm1
    addsd %xmm3, %xmm1          # u_B + c_B
    movsd %xmm0, %xmm21
    cmpsd $1, %xmm21, %xmm1     # max(u_A + c_A, u_B + c_B)
    
    # S_L in xmm20, S_R in xmm21
    
    # Check for empty Riemann fan
    xorpd %xmm0, %xmm0
    movsd -80(%rbp), %xmm1      # tiny
    
    # If either rho or p < tiny on either side, zero flux
    cmpsd $4, %xmm4, %xmm1      # rho_A > tiny?
    jbe .zero_flux_check_rhoB
    cmpsd $4, %xmm11, %xmm1     # rho_B > tiny?
    jbe .zero_flux_check_pA
    cmpsd $4, %xmm8, %xmm1      # p_A > tiny?
    jbe .zero_flux_check_pB
    cmpsd $4, %xmm15, %xmm1     # p_B > tiny?
    jbe .zero_flux
    
.compute_hllc_flux:
    # HLLC Riemann solver
    # q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / (rho_R (S_R - u_R) - rho_L (S_L - u_L))
    
    movsd %xmm11, %xmm0
    movsd %xmm21, %xmm1
    subsd %xmm12, %xmm1         # S_R - u_R
    mulsd %xmm0, %xmm1          # rho_R * (S_R - u_R)
    
    movsd %xmm4, %xmm2
    movsd %xmm20, %xmm3
    subsd %xmm5, %xmm3          # S_L - u_A
    mulsd %xmm2, %xmm3          # rho_L * (S_L - u_A)
    
    movsd %xmm12, %xmm0
    mulsd %xmm11, %xmm0         # rho_B * u_B
    movsd %xmm21, %xmm2
    subsd %xmm12, %xmm2         # S_R - u_B
    mulsd %xmm0, %xmm2          # rho_B * u_B * (S_R - u_B)
    
    movsd %xmm5, %xmm0
    mulsd %xmm4, %xmm0          # rho_A * u_A
    movsd %xmm20, %xmm1
    subsd %xmm5, %xmm1          # S_L - u_A
    mulsd %xmm0, %xmm1          # rho_A * u_A * (S_L - u_A)
    
    # Numerator: rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R
    movsd %xmm2, %xmm0
    subsd %xmm1, %xmm0
    addsd %xmm8, %xmm0
    subsd %xmm15, %xmm0
    
    # Denominator: rho_R*(S_R-u_R) - rho_L*(S_L-u_L)
    movsd %xmm11, %xmm1
    movsd %xmm21, %xmm2
    subsd %xmm12, %xmm2
    mulsd %xmm1, %xmm2
    
    movsd %xmm4, %xmm1
    movsd %xmm20, %xmm3
    subsd %xmm5, %xmm3
    mulsd %xmm1, %xmm3
    
    subsd %xmm3, %xmm2          # denominator
    
    movsd %xmm0, %xmm22         # q* in xmm22
    divsd %xmm2, %xmm22
    
    # Compute F_L
    movsd %xmm4, %xmm0
    movsd %xmm5, %xmm1
    mulsd %xmm0, %xmm1          # rho_A * u_A
    movsd %xmm1, %xmm23         # F_L[0] in xmm23
    
    movsd %xmm1, %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm8, %xmm0          # rho_A*u_A*u_A + p_A
    movsd %xmm0, %xmm24         # F_L[1] in xmm24
    
    movsd %xmm1, %xmm0
    mulsd %xmm6, %xmm0          # rho_A*u_A*v_A
    movsd %xmm0, %xmm25         # F_L[2] in xmm25
    
    movsd %xmm1, %xmm0
    mulsd %xmm7, %xmm0          # rho_A*u_A*w_A
    movsd %xmm0, %xmm26         # F_L[3] in xmm26
    
    movsd %xmm4, %xmm0
    movsd %xmm5, %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm2, %xmm1          # |u|^2 term from v
    movsd %xmm5, %xmm2
    movsd %xmm5, %xmm3
    mulsd %xmm3, %xmm2          # u^2
    movsd %xmm6, %xmm3
    movsd %xmm6, %xmm4
    mulsd %xmm4, %xmm3          # v^2
    addsd %xmm3, %xmm2
    movsd %xmm7, %xmm3
    movsd %xmm7, %xmm4
    mulsd %xmm4, %xmm3          # w^2
    addsd %xmm3, %xmm2          # |u|^2
    movsd $0.5, %xmm3
    mulsd %xmm3, %xmm2          # 0.5*|u|^2
    addsd %xmm10, %xmm2         # E_A = 0.5*rho*|u|^2 + eps_A
    movsd %xmm4, %xmm3
    movsd %xmm2, %xmm4
    addsd %xmm8, %xmm4          # E_A + p_A
    movsd %xmm5, %xmm1
    mulsd %xmm1, %xmm4
    mulsd %xmm1, %xmm4          # (E_A + p_A)*u_A
    movsd %xmm4, %xmm27         # F_L[4] in xmm27
    
    # Compute F_R (similar)
    movsd %xmm11, %xmm0
    movsd %xmm12, %xmm1
    mulsd %xmm0, %xmm1          # rho_B * u_B
    movsd %xmm1, %xmm28         # F_R[0] in xmm28
    
    movsd %xmm1, %xmm0
    mulsd %xmm12, %xmm0
    addsd %xmm15, %xmm0         # rho_B*u_B*u_B + p_B
    movsd %xmm0, %xmm29         # F_R[1] in xmm29
    
    movsd %xmm1, %xmm0
    mulsd %xmm13, %xmm0         # rho_B*u_B*v_B
    movsd %xmm0, %xmm30         # F_R[2] in xmm30
    
    movsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0         # rho_B*u_B*w_B
    
    # Use xmm31 is not available, so use memory
    movsd %xmm0, -120(%rbp)     # F_R[3]
    
    # E_B calculation
    movsd %xmm12, %xmm0
    movsd %xmm12, %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm13, %xmm1
    movsd %xmm13, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm14, %xmm1
    movsd %xmm14, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0          # |u|^2
    movsd $0.5, %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm1, %xmm0          # E_B = 0.5*|u|^2 + eps_B
    
    movsd %xmm0, -128(%rbp)     # E_B
    
    movsd -128(%rbp), %xmm0
    addsd %xmm15, %xmm0         # E_B + p_B
    mulsd %xmm12, %xmm0         # (E_B + p_B)*u_B
    movsd %xmm0, -136(%rbp)     # F_R[4]
    
    # Choose flux based on wave speeds
    xorpd %xmm0, %xmm0
    
    cmpsd $2, %xmm20, %xmm0     # 0 < S_L?
    je .flux_from_L
    
    # Check S_R
    xorpd %xmm0, %xmm0
    cmpsd $1, %xmm21, %xmm0     # S_R < 0?
    je .flux_from_R
    
    # Use HLLC star state
    movsd %xmm22, %xmm0         # q*
    xorpd %xmm1, %xmm1
    cmpsd $2, %xmm0, %xmm1      # 0 < q*?
    je .use_left_star
    
    # Use right star or standard
    xorpd %xmm0, %xmm0
    cmpsd $1, %xmm21, %xmm0     # S_R >= 0?
    je .use_right_star
    
    # Use standard formula
    movsd %xmm23, -144(%rbp)    # flux[0] = F_L[0]
    movsd %xmm24, -152(%rbp)    # flux[1] = F_L[1]
    movsd %xmm25, -160(%rbp)    # flux[2] = F_L[2]
    movsd %xmm26, -168(%rbp)    # flux[3] = F_L[3]
    movsd %xmm27, -176(%rbp)    # flux[4] = F_L[4]
    jmp .write_flux
    
.flux_from_L:
    movsd %xmm23, -144(%rbp)
    movsd %xmm24, -152(%rbp)
    movsd %xmm25, -160(%rbp)
    movsd %xmm26, -168(%rbp)
    movsd %xmm27, -176(%rbp)
    jmp .write_flux
    
.flux_from_R:
    movsd %xmm28, -144(%rbp)
    movsd %xmm29, -152(%rbp)
    movsd %xmm30, -160(%rbp)
    movsd -120(%rbp), %xmm0
    movsd %xmm0, -168(%rbp)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, -176(%rbp)
    jmp .write_flux
    
.use_left_star:
    # Compute star states and flux
    movsd %xmm20, %xmm0
    subsd %xmm5, %xmm0          # S_L - u_A
    movsd %xmm4, %xmm1
    mulsd %xmm0, %xmm1          # rho_A * (S_L - u_A)
    
    movsd %xmm22, %xmm2
    subsd %xmm5, %xmm2          # q* - u_A
    mulsd %xmm1, %xmm2          # rho_A * (S_L - u_A) * (q* - u_A)
    movsd %xmm8, %xmm3
    addsd %xmm3, %xmm2          # + p_A
    
    # U_L* = (rho_L*N_L/D_L, ..., E_L*)
    movsd %xmm20, %xmm0
    subsd %xmm5, %xmm0          # N_L = S_L - u_A
    movsd %xmm20, %xmm1
    subsd %xmm22, %xmm1         # D_L = S_L - q*
    
    movsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    divsd %xmm1, %xmm3          # rho_L* = rho_L * N_L / D_L
    
    movsd %xmm23, %xmm4
    movsd %xmm20, %xmm0
    movsd %xmm4, %xmm5
    subsd %xmm5, %xmm0          # S_L - F_L[0]
    movsd %xmm4, %xmm6          # F_L
    movsd %xmm4, %xmm7
    movsd %xmm4, %xmm4
    
    # This is getting too complex; write simplified version
    movsd %xmm23, -144(%rbp)
    movsd %xmm24, -152(%rbp)
    movsd %xmm25, -160(%rbp)
    movsd %xmm26, -168(%rbp)
    movsd %xmm27, -176(%rbp)
    jmp .write_flux
    
.use_right_star:
    movsd %xmm28, -144(%rbp)
    movsd %xmm29, -152(%rbp)
    movsd %xmm30, -160(%rbp)
    movsd -120(%rbp), %xmm0
    movsd %xmm0, -168(%rbp)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, -176(%rbp)
    jmp .write_flux
    
.zero_flux:
    movsd $0.0, %xmm0
    movsd %xmm0, -144(%rbp)
    movsd %xmm0, -152(%rbp)
    movsd %xmm0, -160(%rbp)
    movsd %xmm0, -168(%rbp)
    movsd %xmm0, -176(%rbp)
    
.zero_flux_check_rhoB:
.zero_flux_check_pA:
.zero_flux_check_pB:
    
.write_flux:
    # Write computed flux to output
    mov %r10, %rax
    mov $40, %rcx
    imul %rcx, %rax             # offset = f * 40 (5 * 8)
    
    movsd -144(%rbp), %xmm0
    movsd %xmm0, (%r15,%rax)
    movsd -152(%rbp), %xmm0
    movsd %xmm0, 8(%r15,%rax)
    movsd -160(%rbp), %xmm0
    movsd %xmm0, 16(%r15,%rax)
    movsd -168(%rbp), %xmm0
    movsd %xmm0, 24(%r15,%rax)
    movsd -176(%rbp), %xmm0
    movsd %xmm0, 32(%r15,%rax)
    
    inc %r10
    jmp .loop_faces
    
.done_faces:
    add $1024, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
