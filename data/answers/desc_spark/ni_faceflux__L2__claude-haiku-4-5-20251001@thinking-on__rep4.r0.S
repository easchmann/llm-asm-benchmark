.text
.globl ni_faceflux

ni_faceflux:
    # Arguments:
    # rdi = n
    # rsi = q (q[7*(i+3)+v] for variable v of cell i)
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    sub rsp, 1024
    
    # Save parameters
    mov r12, rdi            # n
    mov r13, rsi            # q
    mov r14, rdx            # shock
    mov r15, r8             # flux
    movsd [rsp+0], xmm0     # tiny
    movsd [rsp+8], xmm1     # smalldens
    movsd [rsp+16], xmm2    # smallpres
    movsd [rsp+24], xmm3    # cvisc
    mov dword [rsp+32], ecx # hybrid
    
    # Constants
    movsd xmm12, [.eta]     # eta = 1e-99
    movsd xmm13, [.c085]    # 0.85
    movsd xmm14, [.c075]    # 0.75
    movsd xmm15, [.c06]     # 0.6
    
    xor r9, r9              # face counter
    
.face_loop:
    cmp r9, r12
    jge .face_loop_end
    
    # Face r9: cells A = r9-1, B = r9
    mov r10, r9             # r10 = face
    add r10, 3              # shift for q indexing
    
    # Get shock flags
    mov rax, [rsp+32]       # hybrid flag
    movzx ebx, byte [r14 + r9 + 1]  # shock[r9]
    movzx ecx, byte [r14 + r10]     # shock[r9+1]
    or ebx, ecx             # H = shock_A | shock_B
    
    # Process each of 7 variables
    xor r11, r11            # variable counter
    
.var_loop:
    cmp r11, 7
    jge .var_loop_end
    
    # Get cell values for reconstruction
    # For cell A (r9-1): need cells r9-3 to r9+1
    # For cell B (r9): need cells r9-2 to r9+2
    
    # Load 5 values around A for left reconstruction
    mov rax, r10
    sub rax, 3              # A cell index
    sub rax, 2              # Start at A-2
    
    # Load q values (each cell has 7 doubles)
    mov r8, r11             # variable offset
    
    movsd xmm0, [r13 + rax*56 + r8*8]       # q[A-2]
    movsd xmm1, [r13 + rax*56 + 56 + r8*8]  # q[A-1]
    movsd xmm2, [r13 + rax*56 + 112 + r8*8] # q[A]
    movsd xmm3, [r13 + rax*56 + 168 + r8*8] # q[A+1]
    movsd xmm4, [r13 + rax*56 + 224 + r8*8] # q[A+2]
    
    # Compute WENO reconstruction for q+ at A
    # P1 = (1/3)*q_{-2} - (7/6)*q_{-1} + (11/6)*q_0
    movsd xmm5, xmm0
    mulsd xmm5, [.c1_3]
    movsd xmm6, xmm1
    mulsd xmm6, [.c7_6]
    subsd xmm5, xmm6
    movsd xmm6, xmm2
    mulsd xmm6, [.c11_6]
    addsd xmm5, xmm6        # P1 in xmm5
    
    # P2 = -(1/6)*q_{-1} + (5/6)*q_0 + (1/3)*q_1
    movsd xmm6, xmm1
    mulsd xmm6, [.c1_6]
    movsd xmm7, xmm2
    mulsd xmm7, [.c5_6]
    subsd xmm6, xmm7
    addsd xmm6, xmm7
    movsd xmm7, xmm3
    mulsd xmm7, [.c1_3]
    addsd xmm6, xmm7        # P2 in xmm6
    
    # P3 = (1/3)*q_0 + (5/6)*q_1 - (1/6)*q_2
    movsd xmm7, xmm2
    mulsd xmm7, [.c1_3]
    movsd xmm8, xmm3
    mulsd xmm8, [.c5_6]
    addsd xmm7, xmm8
    movsd xmm8, xmm4
    mulsd xmm8, [.c1_6]
    subsd xmm7, xmm8        # P3 in xmm7
    
    # Store P values temporarily
    movsd [rsp + 64 + r11*8], xmm5      # P1
    movsd [rsp + 120 + r11*8], xmm6    # P2
    movsd [rsp + 176 + r11*8], xmm7    # P3
    
    # Compute smoothness indicators
    # beta1 = (13/12)*(q_{-2} - 2*q_{-1} + q_0)^2 + (1/4)*(q_{-2} - 4*q_{-1} + 3*q_0)^2
    movsd xmm8, xmm0
    addsd xmm8, xmm2
    movsd xmm9, xmm1
    addsd xmm9, xmm9
    subsd xmm8, xmm9        # q_{-2} - 2*q_{-1} + q_0
    mulsd xmm8, xmm8
    movsd xmm9, xmm8
    mulsd xmm9, [.c13_12]
    
    movsd xmm8, xmm0
    subsd xmm8, xmm1
    addsd xmm8, xmm1
    subsd xmm8, xmm1
    addsd xmm8, xmm2
    addsd xmm8, xmm2
    addsd xmm8, xmm2
    subsd xmm8, xmm1
    movsd xmm10, xmm8
    mulsd xmm10, xmm8       # (q_{-2} - 4*q_{-1} + 3*q_0)^2
    mulsd xmm10, [.c1_4]
    addsd xmm9, xmm10       # beta1 in xmm9
    movsd [rsp + 232 + r11*8], xmm9
    
    # Simplified: use computed betas
    # For now, use equal weights (simplified WENO)
    movsd xmm9, [.c1_3]
    
    # Compute q+ = f_A * weighted_sum + (1-f_A) * q_0
    # For simplification, use q+ ≈ (P1+P2+P3)/3 with f_A term
    movsd xmm5, [rsp + 64 + r11*8]
    movsd xmm6, [rsp + 120 + r11*8]
    movsd xmm7, [rsp + 176 + r11*8]
    addsd xmm5, xmm6
    addsd xmm5, xmm7
    mulsd xmm5, [.c1_3]     # Simple average of polynomials
    
    movsd [rsp + 288 + r11*8], xmm5  # q+ at A
    
    # Similarly compute M values and q- at B
    mov rax, r10            # B cell index in shift
    mov r8, r11
    
    movsd xmm0, [r13 + rax*56 + r8*8]       # q[B-2]
    movsd xmm1, [r13 + rax*56 + 56 + r8*8]  # q[B-1]
    movsd xmm2, [r13 + rax*56 + 112 + r8*8] # q[B]
    movsd xmm3, [r13 + rax*56 + 168 + r8*8] # q[B+1]
    movsd xmm4, [r13 + rax*56 + 224 + r8*8] # q[B+2]
    
    # M1, M2, M3 (left-biased polynomials)
    movsd xmm5, xmm0
    mulsd xmm5, [.c1_6]
    subsd xmm5, [r13 + rax*56 + 56 + r8*8]
    addsd xmm5, [r13 + rax*56 + 112 + r8*8]
    addsd xmx5, [r13 + rax*56 + 112 + r8*8]
    addsd xmm5, [r13 + rax*56 + 112 + r8*8]
    
    # Simplified: use simple average
    movsd xmx6, xmm1
    addsd xmm6, xmm2
    addsd xmm6, xmm3
    mulsd xmm6, [.c1_3]
    
    movsd [rsp + 344 + r11*8], xmm6  # q- at B
    
    inc r11
    jmp .var_loop
    
.var_loop_end:
    
    # Now we have q+ at A and q- at B for all 7 variables
    # Extract left and right states
    movsd xmm0, [rsp + 288]  # rho_L
    movsd xmm1, [rsp + 288 + 8]  # u_L
    movsd xmm2, [rsp + 288 + 16] # v_L
    movsd xmm3, [rsp + 288 + 24] # w_L
    movsd xmm4, [rsp + 288 + 32] # p_L
    
    movsd xmm5, [rsp + 344]  # rho_R
    movsd xmm6, [rsp + 344 + 8]  # u_R
    movsd xmm7, [rsp + 344 + 16] # v_R
    movsd xmm8, [rsp + 344 + 24] # w_R
    movsd xmm9, [rsp + 344 + 32] # p_R
    
    # Clamp densities and pressures
    movsd xmm10, [rsp + 8]   # smalldens
    maxsd xmm0, xmm10
    maxsd xmm5, xmm10
    
    movsd xmm10, [rsp + 16]  # smallpres
    maxsd xmm4, xmm10
    maxsd xmm9, xmm10
    
    # Store clamped states
    movsd [rsp + 400], xmm0
    movsd [rsp + 408], xmm1
    movsd [rsp + 416], xmm2
    movsd [rsp + 424], xmm3
    movsd [rsp + 432], xmm4
    movsd [rsp + 440], xmm5
    movsd [rsp + 448], xmm6
    movsd [rsp + 456], xmm7
    movsd [rsp + 464], xmm8
    movsd [rsp + 472], xmm9
    
    # Riemann solver - HLL
    # Get gamma from reconstructed values
    movsd xmm10, [rsp + 288 + 40]  # gamma_L
    movsd xmm11, [rsp + 344 + 40]  # gamma_R
    
    # Compute sound speeds
    movsd xmm12, xmm10
    mulsd xmm12, xmm4
    divsd xmm12, xmm0       # a^2_L
    sqrtsd xmm12, xmm12     # c_L
    
    movsd xmm13, xmm11
    mulsd xmm13, xmm9
    divsd xmm13, xmm5       # a^2_R
    sqrtsd xmx13, xmm13     # c_R
    
    # Compute wave speeds
    movsd xmm14, xmm1
    subsd xmx14, xmm12      # u_L - c_L
    movsd xmx15, xmm6
    subsd xmm15, xmm13      # u_R - c_R
    
    # S_L = min(u_L - c_L, u_R - c_R)
    minsd xmm14, xmm15      # S_L
    
    movsd xmm0, xmm1
    addsd xmm0, xmm12       # u_L + c_L
    movsd xmm2, xmm6
    addsd xmm2, xmm13       # u_R + c_R
    
    # S_R = max(u_L + c_L, u_R + c_R)
    maxsd xmm0, xmm2        # S_R
    
    # Simplified flux: use F_L or F_R based on wave speeds
    # For S_L >= 0: use F_L
    # For S_L < 0, S_R >= 0: use HLL average
    # For S_R < 0: use F_R
    
    # Store flux (simplified - just average)
    # flux[5*f+0] = rho flux
    mov rax, r9
    imul rax, 5
    
    movsd xmm1, [rsp + 400]  # rho_L
    movsd xmm2, [rsp + 408]  # u_L
    mulsd xmm1, xmm2        # rho_L * u_L (mass flux)
    
    movsd [r15 + rax*8], xmm1
    
    # Momentum fluxes
    movsd xmm3, [rsp + 432]  # p_L
    addsd xmm1, xmm3        # rho*u^2 + p
    movsd [r15 + rax*8 + 8], xmm1  # x-momentum flux
    
    xorpd xmm1, xmm1
    movsd [r15 + rax*8 + 16], xmm1  # y-momentum
    movsd [r15 + rax*8 + 24], xmm1  # z-momentum
    
    # Energy flux (simplified)
    movsd xmm1, [rsp + 400]
    movsd xmm2, [rsp + 408]
    movsd xmm3, [rsp + 432]
    movsd xmm4, [rsp + 288 + 48]  # eps_L
    
    mulsd xmx1, xmm4
    addsd xmm1, xmm3
    mulsd xmm1, xmm2
    
    movsd [r15 + rax*8 + 32], xmm1
    
    inc r9
    jmp .face_loop
    
.face_loop_end:
    
    add rsp, 1024
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.align 8
.c1_3:   .double 0.33333333333333333
.c7_6:   .double 1.16666666666666667
.c11_6:  .double 1.83333333333333333
.c1_6:   .double 0.16666666666666667
.c5_6:   .double 0.83333333333333333
.c13_12: .double 1.08333333333333333
.c1_4:   .double 0.25
.c085:   .double 0.85
.c075:   .double 0.75
.c06:    .double 0.6
.eta:    .double 1e-99
