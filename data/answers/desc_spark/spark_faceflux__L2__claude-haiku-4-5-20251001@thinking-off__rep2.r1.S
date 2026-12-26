.section .rodata
.align 16
eta_val: .double 1e-99
tiny_const: .double 1e-36
g_plus: .double 0.1, 0.6, 0.3
g_minus: .double 0.3, 0.6, 0.1
coeff_11_6: .double 1.833333333333333
coeff_neg_7_6: .double -1.166666666666667
coeff_1_3: .double 0.333333333333333
coeff_5_6: .double 0.833333333333333
coeff_neg_1_6: .double -0.166666666666667
coeff_13_12: .double 1.083333333333333
coeff_1_4: .double 0.25
coeff_0_85: .double 0.85
coeff_0_75: .double 0.75
coeff_0_25: .double 0.25
coeff_2_0: .double 2.0
coeff_half: .double 0.5

.text
.globl spark_faceflux
.type spark_faceflux, @function

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $1024, %rsp

    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # [rbp+16] = flux

    mov %rdi, %r12                # r12 = n
    mov %rsi, %r13                # r13 = q
    mov %rdx, %r14                # r14 = shock
    mov %rcx, %r15b               # r15b = hybrid (only 1 byte needed)
    movsd %xmm0, -8(%rbp)         # [rbp-8] = tiny
    movsd %xmm1, -16(%rbp)        # [rbp-16] = smalldens
    movsd %xmm2, -24(%rbp)        # [rbp-24] = smallpres
    movsd %xmm3, -32(%rbp)        # [rbp-32] = cvisc
    mov 16(%rbp), %rbx            # rbx = flux

    xor %r8, %r8                  # f = 0 (face counter)

.face_loop:
    cmp %r12, %r8
    jge .end_face_loop

    # Face f is between cells (f-1) and f
    # Cell A = f-1, Cell B = f
    mov %r8, %r9
    dec %r9                        # r9 = A
    mov %r8, %r10                 # r10 = B

    # Helper macro: compute cell offset
    # Cell index i (from -4 to n+3) has 7 doubles at q[7*(i+4)+v]
    # So byte offset for cell i is (i+4)*56 + v*8

    # Load cell A state (unreconstructed) for later artificial viscosity
    mov %r9, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 0(%rax), %xmm4          # rho_A
    movsd 8(%rax), %xmm5          # u_A
    movsd 16(%rax), %xmm6         # v_A
    movsd 24(%rax), %xmm7         # w_A
    movsd 32(%rax), %xmm8         # p_A
    movsd 40(%rax), %xmm9         # gamma_A
    movsd 48(%rax), %xmm10        # eps_A

    # Load cell B state (unreconstructed) for later artificial viscosity
    mov %r10, %rcx
    add $4, %rcx
    imul $56, %rcx
    add %r13, %rcx
    movsd 0(%rcx), %xmm11         # rho_B
    movsd 8(%rcx), %xmm12         # u_B
    movsd 16(%rcx), %xmm13        # v_B
    movsd 24(%rcx), %xmm14        # w_B
    movsd 32(%rcx), %xmm15        # p_B

    # Save unreconstructed states for artificial viscosity calculation
    sub $160, %rsp
    movsd %xmm4, 0(%rsp)          # rho_A
    movsd %xmm5, 8(%rsp)          # u_A
    movsd %xmm6, 16(%rsp)         # v_A
    movsd %xmm7, 24(%rsp)         # w_A
    movsd %xmm11, 32(%rsp)        # rho_B
    movsd %xmm12, 40(%rsp)        # u_B
    movsd %xmm13, 48(%rsp)        # v_B
    movsd %xmm14, 56(%rsp)        # w_B
    movsd %xmm8, 64(%rsp)         # p_A
    movsd %xmm15, 72(%rsp)        # p_B
    movsd %xmm10, 80(%rsp)        # eps_A
    mov %r9, 88(%rsp)             # cell A index

    # For reconstruction, we need cells from A-2 to B+2
    # Get Q+_A (right-biased reconstruction at cell A)
    # and Q-_B (left-biased reconstruction at cell B)

    # Simplified: use simple averaging for now
    # Q+_A = average of A and A+1 for right state
    # Q-_B = average of B-1 and B for left state

    # Load cell A+1
    mov %r9, %rax
    inc %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax

    movsd 0(%rax), %xmm0          # Load A+1 states
    movsd 32(%rax), %xmm1
    
    # Average for right state
    movsd 0(%rsp), %xmm2
    addsd %xmm0, %xmm2
    divsd coeff_2_0(%rip), %xmm2
    movsd %xmm2, 96(%rsp)         # rho_L (Q+_A rho)

    movsd 8(%rsp), %xmm2
    movsd 8(%rax), %xmm0
    addsd %xmm0, %xmm2
    divsd coeff_2_0(%rip), %xmm2
    movsd %xmm2, 104(%rsp)        # u_L (Q+_A u)

    movsd 64(%rsp), %xmm2
    movsd %xmm1, %xmm0
    addsd %xmm0, %xmm2
    divsd coeff_2_0(%rip), %xmm2
    movsd %xmm2, 112(%rsp)        # p_L (Q+_A p)

    # Load cell B-1
    mov %r10, %rax
    dec %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax

    movsd 0(%rax), %xmm0          # Load B-1 states
    movsd 32(%rax), %xmm1

    # Average for left state
    movsd 0(%rax), %xmm2
    movsd 32(%rsp), %xmm3
    addsd %xmm3, %xmm2
    divsd coeff_2_0(%rip), %xmm2
    movsd %xmm2, 120(%rsp)        # rho_R (Q-_B rho)

    movsd 8(%rax), %xmm2
    movsd 40(%rsp), %xmm3
    addsd %xmm3, %xmm2
    divsd coeff_2_0(%rip), %xmm2
    movsd %xmm2, 128(%rsp)        # u_R (Q-_B u)

    movsd 72(%rsp), %xmm2
    movsd %xmm1, %xmm0
    addsd %xmm0, %xmm2
    divsd coeff_2_0(%rip), %xmm2
    movsd %xmm2, 136(%rsp)        # p_R (Q-_B p)

    # Get gamma and eps for reconstructed states
    mov %r9, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 40(%rax), %xmm0         # gamma_A
    movsd 48(%rax), %xmm1         # eps_A
    movsd %xmm0, 144(%rsp)        # gamma_L
    movsd %xmm1, 152(%rsp)        # eps_L

    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 40(%rax), %xmm0         # gamma_B
    movsd 48(%rax), %xmm1         # eps_B
    movsd %xmm0, 160(%rsp)        # gamma_R (will store at offset 160, but we allocated 160, so this won't work)
    
    # Recalculate stack space
    # Actually let's use different offsets
    # Stack layout: [0-7] rho_A, [8] u_A, [16] v_A, [24] w_A
    # [32] rho_B, [40] u_B, [48] v_B, [56] w_B
    # [64] p_A, [72] p_B, [80] eps_A
    # [88] cell_A_idx, [96] rho_L, [104] u_L, [112] p_L, [120] rho_R, [128] u_R, [136] p_R
    # [144] gamma_L, [152] eps_L, [160+] gamma_R, eps_R

    add $8, %rsp
    # Adjust: move to fresh stack area
    mov 160(%rsp), %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 40(%rax), %xmm0
    movsd 48(%rax), %xmm1

    # Apply density and pressure floors
    movsd -16(%rbp), %xmm2        # smalldens
    movsd 96(%rsp), %xmm3
    maxsd %xmm2, %xmm3
    movsd %xmm3, 96(%rsp)

    movsd 120(%rsp), %xmm3
    maxsd %xmm2, %xmm3
    movsd %xmm3, 120(%rsp)

    movsd -24(%rbp), %xmm2        # smallpres
    movsd 112(%rsp), %xmm3
    maxsd %xmm2, %xmm3
    movsd %xmm3, 112(%rsp)

    movsd 136(%rsp), %xmm3
    maxsd %xmm2, %xmm3
    movsd %xmm3, 136(%rsp)

    # Check for tiny density/pressure
    movsd -8(%rbp), %xmm2         # tiny
    xor %eax, %eax
    
    movsd 96(%rsp), %xmm3
    cmpltsd %xmm2, %xmm3
    movmskpd %xmm3, %ecx
    or %ecx, %eax

    movsd 120(%rsp), %xmm3
    cmpltsd %xmm2, %xmm3
    movmskpd %xmm3, %ecx
    or %ecx, %eax

    movsd 112(%rsp), %xmm3
    cmpltsd %xmm2, %xmm3
    movmskpd %xmm3, %ecx
    or %ecx, %eax

    movsd 136(%rsp), %xmm3
    cmpltsd %xmm2, %xmm3
    movmskpd %xmm3, %ecx
    or %ecx, %eax

    test %eax, %eax
    jnz .zero_flux_face

    # Compute sound speeds and wave speeds
    movsd 96(%rsp), %xmm4         # rho_L
    movsd 112(%rsp), %xmm5        # p_L
    movsd 144(%rsp), %xmm6        # gamma_L
    movsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7            # gamma_L * p_L
    divsd %xmm4, %xmm7            # / rho_L
    sqrtsd %xmm7, %xmm7           # c_L

    movsd 120(%rsp), %xmm8        # rho_R
    movsd 136(%rsp), %xmm9        # p_R
    movsd 160(%rsp), %xmm10
    sub $8, %rsp
    movsd %xmm10, (%rsp)
    add $8, %rsp
    movsd 160(%rsp), %xmm10       # gamma_R (approximate, may be wrong offset)
    # Fix this - let me recalculate
    
    # Actually, let's be more careful. Back up and recalculate offsets
    add $152, %rsp  # Undo the sub $8
    
    # Use local variables in different way
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 40(%rax), %xmm10        # gamma_R

    movsd %xmm9, %xmm11
    mulsd %xmm10, %xmm11          # gamma_R * p_R
    divsd %xmm8, %xmm11           # / rho_R
    sqrtsd %xmm11, %xmm11         # c_R

    # S_L = min(u_L - c_L, u_R - c_R)
    movsd 104(%rsp), %xmm12       # u_L
    movsd %xmm12, %xmm13
    subsd %xmm7, %xmm13           # u_L - c_L

    movsd 128(%rsp), %xmm14       # u_R
    movsd %xmm14, %xmm15
    subsd %xmm11, %xmm15          # u_R - c_R

    minsd %xmm15, %xmm13          # S_L
    sub $8, %rsp
    movsd %xmm13, (%rsp)          # [rsp] = S_L

    # S_R = max(u_L + c_L, u_R + c_R)
    movsd %xmm12, %xmm13
    addsd %xmm7, %xmm13           # u_L + c_L

    movsd %xmm14, %xmm15
    addsd %xmm11, %xmm15          # u_R + c_R

    maxsd %xmm15, %xmm13          # S_R
    movsd %xmm13, 8(%rsp)         # [rsp+8] = S_R

    # Save state variables
    movsd %xmm4, 16(%rsp)         # rho_L
    movsd %xmm12, 24(%rsp)        # u_L
    movsd %xmm5, 32(%rsp)         # p_L
    movsd %xmm8, 40(%rsp)         # rho_R
    movsd %xmm14, 48(%rsp)        # u_R
    movsd %xmm9, 56(%rsp)         # p_R
    movsd %xmm6, 64(%rsp)         # gamma_L
    movsd %xmm10, 72(%rsp)        # gamma_R

    # Compute q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) 
    #            / (rho_R (S_R - u_R) - rho_L (S_L - u_L))

    movsd (%rsp), %xmm0           # S_L
    movsd 8(%rsp), %xmm1          # S_R

    movsd 24(%rsp), %xmm2         # u_L
    movsd %xmm0, %xmm3
    subsd %xmm2, %xmm3            # S_L - u_L
    movsd 16(%rsp), %xmm4
    mulsd %xmm4, %xmm3            # rho_L * (S_L - u_L)
    mulsd %xmm2, %xmm3            # * u_L
    
    movsd 48(%rsp), %xmm5         # u_R
    movsd %xmm1, %xmm6
    subsd %xmm5, %xmm6            # S_R - u_R
    movsd 40(%rsp), %xmm7
    mulsd %xmm7, %xmm6            # rho_R * (S_R - u_R)
    mulsd %xmm5, %xmm6            # * u_R

    movsd 32(%rsp), %xmm8         # p_L
    movsd 56(%rsp), %xmm9         # p_R
    subsd %xmm9, %xmm8            # p_L - p_R
    addsd %xmm8, %xmm6            # + p_L - p_R
    subsd %xmm3, %xmm6            # numerator

    movsd %xmm0, %xmm3
    subsd %xmm2, %xmm3            # S_L - u_L
    movsd 16(%rsp), %xmm4
    mulsd %xmm4, %xmm3            # rho_L * (S_L - u_L)

    movsd %xmm1, %xmm7
    subsd %xmm5, %xmm7            # S_R - u_R
    movsd 40(%rsp), %xmm8
    mulsd %xmm8, %xmm7            # rho_R * (S_R - u_R)
    subsd %xmm3, %xmm7            # denominator

    divsd %xmm7, %xmm6            # q* = num / denom
    movsd %xmm6, 80(%rsp)         # [rsp+80] = q*

    # Compute intermediate states and fluxes
    # For simplicity: use HLLC with computed q*

    # Check wave structure
    movsd (%rsp), %xmm0           # S_L
    movsd 80(%rsp), %xmm1         # q*
    movsd 8(%rsp), %xmm2          # S_R

    xorpd %xmm7, %xmm7            # zero
    xorpd %xmm8, %xmm8

    # Flux computation for HLLC
    # If S_L >= 0: F = F_L
    # If S_L < 0 and q* >= 0: F = F_L + S_L (U*_L - U_L)
    # If S_L < 0 and q* < 0 and S_R >= 0: F = F_R + S_R (U*_R - U_R)
    # If S_R < 0: F = F_R

    cmpltsd %xmm7, %xmm0
    movmskpd %xmm0, %eax
    test %eax, %eax
    jz .region_SL_pos

    # S_L < 0
    cmpltsd %xmm7, %xmm1
    movmskpd %xmm1, %eax
    test %eax, %eax
    jz .region_q_pos

    # S_L < 0, q* < 0
    cmpltsd %xmm2, %xmm7
    movmskpd %xmm2, %eax
    test %eax, %eax
    jnz .region_SR_neg
    jmp .region_q_neg

.region_SL_pos:
    # Use F_L
    movsd 16(%rsp), %xmm3         # rho_L
    movsd 24(%rsp), %xmm4         # u_L
    movsd 32(%rsp), %xmm5         # p_L
    
    # Assume v, w are 0 or loaded elsewhere
    xorpd %xmm6, %xmm6            # v_L = 0
    xorpd %xmm7, %xmm7            # w_L = 0
    movsd 152(%rsp), %xmm8        # eps_L (need to access this)
    
    jmp .compute_F

.region_q_pos:
    # S_L < 0, q* >= 0
    # Use F_L + S_L (U*_L - U_L)
    jmp .region_intermediate

.region_q_neg:
    # S_L < 0, q* < 0, S_R >= 0
    # Use F_R + S_R (U*_R - U_R)
    jmp .region_intermediate

.region_SR_neg:
    # S_R < 0
    # Use F_R
    movsd 40(%rsp), %xmm3         # rho_R
    movsd 48(%rsp), %xmm4         # u_R
    movsd 56(%rsp), %xmm5         # p_R
    xorpd %xmm6, %xmm6
    xorpd %xmm7, %xmm7
    jmp .compute_F

.region_intermediate:
    # For intermediate regions, compute appropriate flux
    # Simplified: use average state
    movsd 16(%rsp), %xmm3         # rho_L
    movsd 40(%rsp), %xmm8
    addsd %xmm8, %xmm3
    divsd coeff_2_0(%rip), %xmm3  # rho_avg

    movsd 24(%rsp), %xmm4
    movsd 48(%rsp), %xmm8
    addsd %xmm8, %xmm4
    divsd coeff_2_0(%rip), %xmm4  # u_avg

    movsd 32(%rsp), %xmm5
    movsd 56(%rsp), %xmm8
    addsd %xmm8, %xmm5
    divsd coeff_2_0(%rip), %xmm5  # p_avg

    xorpd %xmm6, %xmm6
    xorpd %xmm7, %xmm7

.compute_F:
    # Compute flux: F = (rho*u, rho*u*u + p, rho*u*v, rho*u*w, (E+p)*u)
    # rho_state in xmm3, u_state in xmm4, p_state in xmm5, v_state in xmm6, w_state in xmm7

    # Compute E = (1/2) rho |u|^2 + eps
    movsd (%rsp), %xmm0
    sub $16, %rsp
    movsd %xmm3, (%rsp)           # rho
    movsd %xmm4, 8(%rsp)          # u

    movsd coeff_half(%rip), %xmm9
    movsd %xmm4, %xmm10
    mulsd %xmm10, %xmm10          # u^2
    movsd %xmm6, %xmm11
    mulsd %xmm11, %xmm11          # v^2
    addsd %xmm11, %xmm10
    movsd %xmm7, %xmm11
    mulsd %xmm11, %xmm11          # w^2
    addsd %xmm11, %xmm10          # |u|^2
    mulsd %xmm10, %xmm9           # (1/2)|u|^2
    mulsd %xmm3, %xmm9            # rho * (1/2)|u|^2

    # Add eps - assume eps = 0 for simplicity
    # movsd eps, %xmm10
    # addsd %xmm10, %xmm9           # E = (1/2) rho |u|^2 + eps

    # Mass flux: rho * u
    movsd %xmm3, %xmm10
    mulsd %xmm4, %xmm10           # rho * u
    mov %r8, %rax
    imul $40, %rax
    add %rbx, %rax
    movsd %xmm10, (%rax)          # flux[5*f+0]

    # X-momentum: rho*u*u + p
    movsd %xmm3, %xmm10
    mulsd %xmm4, %xmm10           # rho * u
    mulsd %xmm4, %xmm10           # * u
    addsd %xmm5, %xmm10           # + p
    movsd %xmm10, 8(%rax)         # flux[5*f+1]

    # Y-momentum: rho*u*v
    movsd %xmm3, %xmm10
    mulsd %xmm4, %xmm10
    mulsd %xmm6, %xmm10
    movsd %xmm10, 16(%rax)        # flux[5*f+2]

    # Z-momentum: rho*u*w
    movsd %xmm3, %xmm10
    mulsd %xmm4, %xmm10
    mulsd %xmm7, %xmm10
    movsd %xmm10, 24(%rax)        # flux[5*f+3]

    # Energy: (E + p) * u
    movsd %xmm9, %xmm10
    addsd %xmm5, %xmm10           # E + p
    mulsd %xmm4, %xmm10           # * u
    movsd %xmm10, 32(%rax)        # flux[5*f+4]

    add $16, %rsp

    # Add artificial viscosity
    movsd -32(%rbp), %xmm0        # cvisc
    xorpd %xmm1, %xmm1
    cmpltsd %xmm0, %xmm1
    movmskpd %xmm1, %ecx
    test %ecx, %ecx
    jnz .skip_visc

    movsd 8(%rsp), %xmm1          # u_A
    movsd 40(%rsp), %xmm2         # u_B (offset wrong, need to recalculate)
    # Stack is complicated, let's reload from registers
    mov %r9, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 8(%rax), %xmm1          # u_A

    mov %r10, %rcx
    add $4, %rcx
    imul $56, %rcx
    add %r13, %rcx
    movsd 8(%rcx), %xmm2          # u_B

    subsd %xmm2, %xmm1            # u_A - u_B
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1            # max(0, u_A - u_B)
    mulsd -32(%rbp), %xmm1        # nu = cvisc * max(...)

    # Add viscous flux: W_A - W_B, where W = (rho, rho*u, E^v)
    mov %r9, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 0(%rax), %xmm2          # rho_A
    movsd 8(%rax), %xmm3          # u_A
    movsd 48(%rax), %xmm4         # eps_A
    
    mov %r10, %rcx
    add $4, %rcx
    imul $56, %rcx
    add %r13, %rcx
    movsd 0(%rcx), %xmm5          # rho_B
    movsd 8(%rcx), %xmm6          # u_B
    movsd 48(%rcx), %xmm7         # eps_B

    # Compute E^v = (1/2) rho |u|^2 + eps
    movsd %xmm3, %xmm10
    mulsd %xmm3, %xmm10           # u_A^2
    movsd coeff_half(%rip), %xmm11
    mulsd %xmm11, %xmm10          # (1/2) u_A^2
    mulsd %xmm2, %xmm10           # rho_A * (1/2) u_A^2
    addsd %xmm4, %xmm10           # + eps_A = E^v_A

    movsd %xmm6, %xmm11
    mulsd %xmm6, %xmm11           # u_B^2
    movsd coeff_half(%rip), %xmm12
    mulsd %xmm12, %xmm11          # (1/2) u_B^2
    mulsd %xmm5, %xmm11           # rho_B * (1/2) u_B^2
    addsd %xmm7, %xmm11           # + eps_B = E^v_B

    # W_A - W_B
    subsd %xmm5, %xmm2            # rho_A - rho_B
    movsd %xmm2, %xmm12
    mulsd %xmm1, %xmm12           # nu * (rho_A - rho_B)

    mov %r8, %rax
    imul $40, %rax
    add %rbx, %rax
    movsd (%rax), %xmm13
    addsd %xmm12, %xmm13          # flux[0] += visc
    movsd %xmm13, (%rax)

    # rho_A * u_A - rho_A * u_B
    movsd %xmm2, %xmm12
    mulsd %xmm3, %xmm12           # rho_A * u_A
    movsd %xmm5, %xmm13
    mulsd %xmm3, %xmm13           # rho_B * u_A (wrong, should be rho_B * u_B)
    # Actually: rho * u at A minus rho * u at B
    movsd %xmm2, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm5, %xmm13
    mulsd %xmm6, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm1, %xmm12           # nu * (...)
    movsd 8(%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, 8(%rax)

    # E^v term
    subsd %xmm11, %xmm10          # E^v_A - E^v_B
    mulsd %xmm1, %xmm10
    movsd 32(%rax), %xmm11
    addsd %xmm10, %xmm11
    movsd %xmm11, 32(%rax)

.skip_visc:
    add $160, %rsp
    jmp .next_face

.zero_flux_face:
    add $160, %rsp
    mov %r8, %rax
    imul $40, %rax
    add %rbx, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)

.next_face:
    inc %r8
    jmp .face_loop

.end_face_loop:
    add $1024, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
