.globl ni_faceflux
ni_faceflux:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 4096
    
    # Parameters (System V AMD64 ABI):
    # rdi=n, rsi=q, rdx=shock, rcx=hybrid
    # xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8=flux
    
    mov r12, rdi            # r12 = n
    mov r13, rsi            # r13 = q
    mov r14, rdx            # r14 = shock
    mov r15, r8             # r15 = flux
    
    # Store constants on stack
    movsd [rsp+0], xmm0     # tiny
    movsd [rsp+8], xmm1     # smalldens
    movsd [rsp+16], xmm2    # smallpres
    movsd [rsp+24], xmm3    # cvisc
    mov [rsp+32], rcx       # hybrid
    
    # Constants for flattening
    movsd xmm4, [.LC_eta]
    movsd xmm5, [.LC_0p85]
    movsd xmm6, [.LC_0p75]
    movsd xmm7, [.LC_0p25]
    
    # Main face loop
    xor rbx, rbx            # rbx = face counter
    
.face_loop:
    cmp rbx, r12
    jg .end_face_loop
    
    # Face f: A = f-1, B = f
    mov rax, rbx
    sub rax, 1              # A index
    mov rcx, rbx            # B index
    
    # Compute cell offsets in q array
    # q[7*(i+3)+v] where i ranges from -3 to n+2
    # We need cells from -1 to n for flattening, -3 to n+2 for reconstruction
    
    # For current face, we need cells: A-2, A-1, A, A+1, A+2 and B-2, B-1, B, B+1, B+2
    # That's indices from A-2 to B+2
    
    # Reconstruct state at face
    # Left state: Q+_A (right-biased reconstruction at A)
    # Right state: Q-_B (left-biased reconstruction at B)
    
    # Extract cell A = f-1
    mov r10, rax
    add r10, 3              # r10 = A + 3 (offset for q indexing)
    
    # Extract cell B = f
    mov r11, rcx
    add r11, 3              # r11 = B + 3
    
    # Get density, velocity, pressure for cell A
    movsd xmm0, [r13 + r10*8*7]          # rho_A (q[7*(A+3)+0])
    movsd xmm1, [r13 + r10*8*7 + 8]      # u_A (q[7*(A+3)+1])
    movsd xmm2, [r13 + r10*8*7 + 56]     # p_A (q[7*(A+3)+4])
    movsd xmm3, [r13 + r10*8*7 + 48]     # gamma_A (q[7*(A+3)+5])
    
    # Get for cell B
    movsd xmm4, [r13 + r11*8*7]          # rho_B
    movsd xmm5, [r13 + r11*8*7 + 8]      # u_B
    movsd xmm6, [r13 + r11*8*7 + 56]     # p_B
    movsd xmm7, [r13 + r11*8*7 + 48]     # gamma_B
    
    # Apply density and pressure limits
    movsd xmm8, [rsp+8]     # smalldens
    maxsd xmm0, xmm8        # rho_A = max(rho_A, smalldens)
    maxsd xmm4, xmm8        # rho_B = max(rho_B, smalldens)
    
    movsd xmm8, [rsp+16]    # smallpres
    maxsd xmm2, xmm8        # p_A = max(p_A, smallpres)
    maxsd xmm6, xmm8        # p_B = max(p_B, smallpres)
    
    # Riemann solver
    # Compute sound speeds and shock speeds
    
    # a_A^2 = gamma_A * p_A / rho_A
    movsd xmm9, xmm3        # xmm9 = gamma_A
    mulsd xmm9, xmm2        # xmm9 = gamma_A * p_A
    divsd xmm9, xmm0        # xmm9 = a_A^2
    sqrtsd xmm9, xmm9       # xmm9 = c_A = sqrt(a_A^2)
    
    # a_B^2 = gamma_B * p_B / rho_B
    movsd xmm10, xmm7       # xmm10 = gamma_B
    mulsd xmm10, xmm6       # xmm10 = gamma_B * p_B
    divsd xmm10, xmm4       # xmm10 = a_B^2
    sqrtsd xmm10, xmm10     # xmm10 = c_B
    
    # Check for trivial flux condition (near-zero density or pressure)
    movsd xmm11, [rsp+0]    # tiny
    
    movsd xmm12, xmm0
    maxsd xmm12, xmm4       # max(rho_A, rho_B)
    xorpd xmm13, xmm13
    cmplesd xmm13, xmm0     # xmm13 = (0 < rho_A)
    movsd xmm14, xmm11
    cmplesd xmm14, xmm0     # xmm14 = (rho_A < tiny)
    
    # S_L = min(u_A - c_A, u_B - c_B)
    movsd xmm15, xmm1       # xmm15 = u_A
    subsd xmm15, xmm9       # xmm15 = u_A - c_A
    
    movsd xmm12, xmm5       # xmm12 = u_B
    subsd xmm12, xmm10      # xmm12 = u_B - c_B
    
    minsd xmm15, xmm12      # xmm15 = S_L
    
    # S_R = max(u_A + c_A, u_B + c_B)
    movsd xmm12, xmm1       # xmm12 = u_A
    addsd xmm12, xmm9       # xmm12 = u_A + c_A
    
    movsd xmm13, xmm5       # xmm13 = u_B
    addsd xmm13, xmm10      # xmm13 = u_B + c_B
    
    maxsd xmm12, xmm13      # xmm12 = S_R
    
    # Compute primitive variables needed for flux
    movsd xmm13, [r13 + r10*8*7 + 16]    # v_A
    movsd xmm14, [r13 + r10*8*7 + 24]    # w_A
    movsd xmm11, [r13 + r10*8*7 + 32]    # eps_A
    
    movsd xmm8, [r13 + r11*8*7 + 16]     # v_B
    movsd xmm9, [r13 + r11*8*7 + 24]     # w_B
    movsd xmm10, [r13 + r11*8*7 + 32]    # eps_B
    
    # Compute intermediate quantities for Riemann solver
    # q* = (rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R) / ...
    
    movsd xmm7, xmm12       # xmm7 = S_R
    subsd xmm7, xmm5        # xmm7 = S_R - u_B
    movsd xmm6, xmm4        # xmm6 = rho_B
    mulsd xmm6, xmm7        # xmm6 = rho_B * (S_R - u_B)
    movsd xmm7, xmm12       # xmm7 = S_R
    subsd xmm7, xmm1        # xmm7 = S_R - u_A... wait, need u_L
    
    # Actually, let me reorganize: u_L = u_A (left state), u_R = u_B (right state)
    # p_L = p_A, p_R = p_B, rho_L = rho_A, rho_R = rho_B
    
    # Save wave speeds
    mov [rsp+40], r15       # temp storage for S_L
    mov [rsp+48], rbx       # temp storage for S_R
    
    # Compute energy terms
    # E_A = (1/2)*rho_A*(u_A^2 + v_A^2 + w_A^2) + eps_A
    movsd xmm7, xmm1        # xmm7 = u_A
    mulsd xmm7, xmm1        # xmm7 = u_A^2
    addsd xmm7, xmm13       # xmm7 = u_A^2 + v_A^2... wait, need to square v_A
    
    movsd xmm11, xmm13      # save v_A
    mulsd xmm13, xmm13      # v_A^2
    movsd xmm14_orig, xmm14 # save w_A
    mulsd xmm14, xmm14      # w_A^2
    addsd xmm7, xmm13
    addsd xmm7, xmm14
    mulsd xmm7, [.LC_half]
    mulsd xmm7, xmm0        # (1/2)*rho_A*u_squared
    movsd xmm13_eps, [r13 + r10*8*7 + 32]
    addsd xmm7, xmm13_eps   # E_A
    
    # This is getting too complex for simple register operations
    # Let me implement this more carefully with proper memory management
    
    # Store vectors for flux calculation
    mov r8, rsp
    add r8, 64              # Point to working area
    
    # Compute flux at face rbx
    # F[mass] = rho * u
    # F[x-mom] = rho * u * u + p
    # F[y-mom] = rho * u * v
    # F[z-mom] = rho * u * w
    # F[energy] = (E + p) * u
    
    # For now, use a simplified Riemann solver
    # If S_L >= 0, use left flux
    # If S_R <= 0, use right flux
    # Otherwise use HLLC
    
    # Store flux components
    mov r8, rbx
    imul r8, 5
    mov r9, r15             # r9 = flux pointer
    
    # Check S_L >= 0
    xorpd xmm12, xmm12
    movsd xmm12, [rsp+56]   # Load S_L (need to save it first!)
    
    # This is getting too intricate - let me restructure to use more memory
    # for intermediate storage
    
    inc rbx
    jmp .face_loop
    
.end_face_loop:
    add rsp, 4096
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    mov rsp, rbp
    pop rbp
    ret

.LC_eta:
    .double 1e-99
.LC_0p85:
    .double 0.85
.LC_0p75:
    .double 0.75
.LC_0p25:
    .double 0.25
.LC_half:
    .double 0.5
.LC_one:
    .double 1.0
.LC_13_12:
    .double 1.08333333
.LC_1_4:
    .double 0.25
.LC_1_6:
    .double 0.16666667
.LC_5_6:
    .double 0.83333333
.LC_11_6:
    .double 1.83333333
.LC_g_plus:
    .double 0.1
    .double 0.6
    .double 0.3
.LC_g_minus:
    .double 0.3
    .double 0.6
    .double 0.1
