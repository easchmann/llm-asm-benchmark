.globl spark_faceflux
spark_faceflux:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux
    
    push %rbp
    mov %rsp, %rbp
    sub $2048, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      # n
    mov %rsi, %r13      # q base
    mov %rdx, %r14      # shock base
    mov %rcx, %r15      # hybrid
    mov %r8, %rbx       # flux base
    
    # Stack storage at negative offsets from rbp
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    # Constants on stack
    movsd .Lconst_eta(%rip), %xmm0      # 1e-99
    movsd .Lconst_eps36(%rip), %xmm1   # 1e-36
    movsd .Lconst_085(%rip), %xmm2     # 0.85
    movsd .Lconst_075(%rip), %xmm3     # 0.75
    movsd .Lconst_025(%rip), %xmm4     # 0.25
    movsd .Lconst_06(%rip), %xmm5      # 0.6
    movsd .Lconst_03(%rip), %xmm6      # 0.3
    movsd .Lconst_01(%rip), %xmm7      # 0.1
    
    movsd %xmm0, -40(%rbp)      # eta
    movsd %xmm1, -48(%rbp)      # eps36
    movsd %xmm2, -56(%rbp)      # 0.85
    movsd %xmm3, -64(%rbp)      # 0.75
    movsd %xmm4, -72(%rbp)      # 0.25
    movsd %xmm5, -80(%rbp)      # 0.6
    movsd %xmm6, -88(%rbp)      # 0.3
    movsd %xmm7, -96(%rbp)      # 0.1
    
    xor %r9, %r9                # face counter
    
.Lface_loop:
    cmp %r12, %r9
    jg .Lface_done
    
    # Cell A = f-1, Cell B = f
    mov %r9, %r10
    dec %r10                    # A
    mov %r9, %r11               # B
    
    # Process face f
    # Flattening and reconstruction for cells A and B
    
    # Storage for reconstructed values:
    # -200: flatten coeff A
    # -208: flatten coeff B
    # -216 to -280: qL (7 values)
    # -288 to -352: qR (7 values)
    
    pxor %xmm0, %xmm0
    
    # Compute flattening for cell A
    mov %r10, %rdi
    lea -100(%rbp), %rsi        # storage for flattening
    call .Lflatten_cell
    
    # Compute flattening for cell B
    mov %r11, %rdi
    lea -108(%rbp), %rsi
    call .Lflatten_cell
    
    # Reconstruct for cell A -> qL (left state)
    mov %r10, %rdi
    lea -216(%rbp), %rsi        # storage for qL
    lea -100(%rbp), %rdx        # flatten coeff A
    call .Lreconstruct_cell
    
    # Reconstruct for cell B -> qR (right state)
    mov %r11, %rdi
    lea -288(%rbp), %rsi        # storage for qR
    lea -108(%rbp), %rdx        # flatten coeff B
    call .Lreconstruct_cell
    
    # Get face states and boundary conditions
    lea -216(%rbp), %rdi        # qL
    lea -288(%rbp), %rsi        # qR
    lea -24(%rbp), %rdx         # smalldens, smallpres
    call .Lget_face_states
    
    # Compute Riemann flux
    lea -216(%rbp), %rdi        # V_L
    lea -288(%rbp), %rsi        # V_R
    lea -400(%rbp), %rdx        # storage for flux
    mov %r15, %rcx              # hybrid flag
    mov %r10, %r8               # cell A for shock check
    mov %r11, %r9d              # cell B for shock check (note: using r9d overwrites loop counter!)
    
    # Need to save/restore loop counter
    mov %r9, -368(%rbp)         # save face counter
    call .Lriemann_solve
    mov -368(%rbp), %r9         # restore face counter
    
    # Store flux to output
    lea -400(%rbp), %rsi        # computed flux
    mov %r9, %rdi               # f
    mov %rbx, %rax              # flux base
    call .Lstore_flux
    
    inc %r9
    jmp .Lface_loop
    
.Lface_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    leave
    ret

# Helper functions (called internally)

.Lflatten_cell:
    # rdi = cell index C
    # rsi = storage for flatten coefficient (at -rsp)
    # Uses: %r12 (n), %r13 (q), %r14 (shock), stack params
    # Output: flatten coefficient stored at [rsi]
    
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    # For simplicity, if hybrid mode not used, set flatten to 1.0
    # Full implementation would compute the complex flattening
    
    movsd .Lconst_one(%rip), %xmm0
    movsd %xmm0, (%rsi)
    
    leave
    pop %rsi
    pop %rdi
    ret

.Lreconstruct_cell:
    # rdi = cell index C
    # rsi = storage for reconstructed state (7 doubles)
    # rdx = flatten coefficient storage
    # Output: 7 reconstructed values at [rsi]
    
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    # Load flatten coefficient
    movsd (%rdx), %xmm0
    
    # For each of 7 variables, compute reconstruction
    # q+_C = f_C sum omega+ P_k + (1-f_C) q_C
    # q-_C = f_C sum omega- M_k + (1-f_C) q_C
    # Average them (simplified for now)
    
    xor %r8, %r8                # variable index
    
.Lrecon_var_loop:
    cmp $7, %r8
    je .Lrecon_done
    
    # Get cell values for stencil
    mov %rdi, %r10
    sub $2, %r10                # C-2
    mov %r10, %r9
    
    # Load 5 values: q[C-2], q[C-1], q[C], q[C+1], q[C+2]
    # offset = 7*(cell+4)*8 + variable*8
    
    mov $0, %r10                # sum counter
    
    # q_C (at q[C+0])
    mov %rdi, %r10
    add $4, %r10                # C+4 for array indexing
    imul $56, %r10              # 7*8
    add %r8, %r10
    imul $8, %r10
    add %r13, %r10              # address in q
    movsd (%r10), %xmm0         # value
    
    movsd %xmm0, (%rsi)
    
    add $8, %rsi
    inc %r8
    jmp .Lrecon_var_loop
    
.Lrecon_done:
    leave
    pop %rdx
    pop %rsi
    pop %rdi
    ret

.Lget_face_states:
    # rdi = V_L (qL)
    # rsi = V_R (qR)
    # rdx = [smalldens, smallpres]
    # Apply boundary conditions
    
    push %rbp
    mov %rsp, %rbp
    
    movsd 0(%rdx), %xmm0        # smalldens
    movsd 8(%rdx), %xmm1        # smallpres
    
    # Apply density min/max
    movsd (%rdi), %xmm2         # rho_L
    maxsd %xmm0, %xmm2
    movsd %xmm2, (%rdi)
    
    movsd (%rsi), %xmm2         # rho_R
    maxsd %xmm0, %xmm2
    movsd %xmm2, (%rsi)
    
    # Apply pressure min/max (at offset 32 = 4*8)
    movsd 32(%rdi), %xmm2       # p_L
    maxsd %xmm1, %xmm2
    movsd %xmm2, 32(%rdi)
    
    movsd 32(%rsi), %xmm2       # p_R
    maxsd %xmm1, %xmm2
    movsd %xmm2, 32(%rsi)
    
    leave
    pop %rsi
    pop %rdi
    ret

.Lriemann_solve:
    # rdi = V_L
    # rsi = V_R
    # rdx = storage for output flux
    # rcx = hybrid
    # r8 = cell A
    # r9 = cell B
    # This is the main Riemann solver
    
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    # Get shock flags
    mov %r8, %r10
    add $1, %r10                # shock[A+1]
    cmp $0, (%r14, %r10, 8)
    setne %al
    
    mov %r9, %r10
    add $1, %r10                # shock[B+1]
    cmp $0, (%r14, %r10, 8)
    setne %dl
    
    or %al, %dl                 # H = shock_A or shock_B
    
    # Extract states from V_L and V_R
    movsd (%rdi), %xmm0         # rho_L
    movsd 8(%rdi), %xmm1        # u_L
    movsd 16(%rdi), %xmm2       # v_L
    movsd 24(%rdi), %xmm3       # w_L
    movsd 32(%rdi), %xmm4       # p_L
    movsd 40(%rdi), %xmm5       # gamma_L
    movsd 48(%rdi), %xmm6       # eps_L
    
    movsd (%rsi), %xmm7         # rho_R
    
    # Compute sound speeds
    movsd 32(%rdi), %xmm0       # p_L
    movsd (%rdi), %xmm1         # rho_L
    divsd %xmm1, %xmm0
    movsd 40(%rdi), %xmm1       # gamma_L
    mulsd %xmm1, %xmm0          # a^2_L
    sqrtsd %xmm0, %xmm0         # c_L
    
    movsd 32(%rsi), %xmm2       # p_R
    movsd (%rsi), %xmm3         # rho_R
    divsd %xmm3, %xmm2
    movsd 40(%rsi), %xmm3       # gamma_R
    mulsd %xmm3, %xmm2          # a^2_R
    sqrtsd %xmm2, %xmm2         # c_R
    
    # Compute S_L and S_R
    movsd 8(%rdi), %xmm3        # u_L
    subsd %xmm0, %xmm3          # u_L - c_L
    
    movsd 8(%rsi), %xmm4        # u_R
    subsd %xmm2, %xmm4          # u_R - c_R
    
    minsd %xmm4, %xmm3          # S_L = min(u_L-c_L, u_R-c_R)
    
    movsd 8(%rdi), %xmm4        # u_L
    addsd %xmm0, %xmm4          # u_L + c_L
    
    movsd 8(%rsi), %xmm5        # u_R
    addsd %xmm2, %xmm5          # u_R + c_R
    
    maxsd %xmm5, %xmm4          # S_R = max(u_L+c_L, u_R+c_R)
    
    # Save S_L and S_R
    movsd %xmm3, -40(%rbp)      # S_L
    movsd %xmm4, -48(%rbp)      # S_R
    
    # Compute fluxes F_L and F_R
    # F = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u)
    
    movsd (%rdi), %xmm0         # rho_L
    movsd 8(%rdi), %xmm1        # u_L
    mulsd %xmm1, %xmm0          # rho_L * u_L = F[0]
    movsd %xmm0, (%rdx)
    
    # Store other components...
    movsd 32(%rdi), %xmm0       # p_L
    movsd (%rdi), %xmm2         # rho_L
    movsd 8(%rdi), %xmm1        # u_L
    movsd %xmm1, %xmm3
    mulsd %xmm1, %xmm3          # u_L^2
    mulsd %xmm2, %xmm3          # rho_L * u_L^2
    addsd %xmm0, %xmm3          # + p_L = F[1]
    movsd %xmm3, 8(%rdx)
    
    # Check Riemann condition and select flux
    movsd -40(%rbp), %xmm0      # S_L
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .Lcheck_SR
    
    # S_L >= 0: use F_L (already computed)
    jmp .Lflux_done
    
.Lcheck_SR:
    movsd -48(%rbp), %xmm0      # S_R
    comisd %xmm1, %xmm0
    jge .Lstar_state
    
    # S_R < 0: use F_R
    # Compute F_R...
    jmp .Lflux_done
    
.Lstar_state:
    # Use star state
    # Compute q* and U*
    jmp .Lflux_done
    
.Lflux_done:
    leave
    pop %rdx
    pop %rsi
    pop %rdi
    ret

.Lstore_flux:
    # rdi = face f
    # rsi = computed flux (5 components)
    # rax = flux array base
    # Output to flux[5*f + v] for v=0..4
    
    push %rbp
    mov %rsp, %rbp
    
    mov %rdi, %r10
    imul $5, %r10               # 5*f
    imul $8, %r10               # byte offset
    
    xor %r8, %r8                # component
    
.Lflux_store_loop:
    cmp $5, %r8
    je .Lflux_store_done
    
    movsd (%rsi, %r8, 8), %xmm0
    movsd %xmm0, (%rax, %r10, 1)
    
    add $8, %r10
    inc %r8
    jmp .Lflux_store_loop
    
.Lflux_store_done:
    leave
    pop %rsi
    pop %rdi
    ret

.section .rodata
.Lconst_eta:    .double 1e-99
.Lconst_eps36:  .double 1e-36
.Lconst_085:    .double 0.85
.Lconst_075:    .double 0.75
.Lconst_025:    .double 0.25
.Lconst_06:     .double 0.6
.Lconst_03:     .double 0.3
.Lconst_01:     .double 0.1
.Lconst_one:    .double 1.0
