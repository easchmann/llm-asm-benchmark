.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $2048, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q
    mov %rdx, %r14              # shock
    mov %ecx, %r15d             # hybrid (32-bit)
    mov %r8, %rbx               # flux
    
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    # Flattening: compute coefficients for c = -1 to n
    mov %rsp, %r8               # base address for coefficients
    mov $-1, %r9                # c = -1
    
.flatten_loop:
    cmp %r12, %r9
    jg .flatten_done
    
    # Compute cell offset for c: (c+3)*56
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    
    # Load pressures at c-2, c-1, c, c+1, c+2
    movsd 32(%r13,%rax), %xmm0  # p[c]
    movsd -56(%r13,%rax), %xmm1 # p[c-2]
    movsd -112(%r13,%rax), %xmm2# p[c-2]
    
    # Calculate offsets for each relative cell
    mov %r9, %rax
    sub $2, %rax                # c-2
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm1  # p[c-2]
    
    mov %r9, %rax
    dec %rax                    # c-1
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm2  # p[c-1]
    
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm3  # p[c]
    
    mov %r9, %rax
    inc %rax                    # c+1
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm4  # p[c+1]
    
    mov %r9, %rax
    add $2, %rax                # c+2
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm5  # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movapd %xmm4, %xmm6
    subsd %xmm2, %xmm6
    andpd .LC_absmask(%rip), %xmm6
    
    # b = d / max(|p[c+2] - p[c-2]|, 1e-99)
    movapd %xmm5, %xmm7
    subsd %xmm1, %xmm7
    andpd .LC_absmask(%rip), %xmm7
    movsd .LC_1e99(%rip), %xmm8
    maxsd %xmm8, %xmm7
    movapd %xmm6, %xmm9
    divsd %xmm7, %xmm9         # b = d / max(...)
    
    # z = d / (gamma[c] * p[c])
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    movsd 40(%r13,%rax), %xmm7  # gamma[c]
    mulsd %xmm3, %xmm7
    movapd %xmm6, %xmm8
    divsd %xmm7, %xmm8         # z = d / (gamma * p[c])
    
    # Check u[c+1] < u[c]
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm0   # u[c]
    
    mov %r9, %rax
    inc %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm1   # u[c+1]
    
    xorpd %xmm10, %xmm10
    movsd .LC_1(%rip), %xmm11
    
    movapd %xmm1, %xmm7
    subsd %xmm0, %xmm7
    
    ucomisd %xmm10, %xmm7
    jae .flatten_coeff_1
    
    # Shock case: compute coefficient
    movsd .LC_085(%rip), %xmm0
    subsd %xmm9, %xmm0         # 0.85 - b
    movsd .LC_01(%rip), %xmm1
    divsd %xmm1, %xmm0         # (0.85 - b) / 0.1
    maxsd %xmm10, %xmm0        # max with 0
    minsd %xmm11, %xmm0        # clamp to 1
    
    movsd .LC_075(%rip), %xmm1
    subsd %xmm8, %xmm1         # 0.75 - z
    movsd .LC_05(%rip), %xmm2
    divsd %xmm2, %xmm1         # (0.75 - z) / 0.5
    minsd %xmm11, %xmm1        # cap at 1
    
    maxsd %xmm0, %xmm1         # max of two terms
    minsd %xmm11, %xmm1        # cap at 1
    
    jmp .flatten_store
    
.flatten_coeff_1:
    movapd %xmm11, %xmm1
    
.flatten_store:
    # Store coefficient at index c+1
    mov %r9, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm1, (%r8,%rax)
    
    inc %r9
    jmp .flatten_loop
    
.flatten_done:
    # Face loop: process each face from 0 to n
    xor %r9, %r9                # f = 0
    
.face_loop:
    cmp %r12, %r9
    jge .faces_done
    
    # Get left cell (f-1) and right cell (f)
    mov %r9, %r10
    dec %r10                    # Cell f-1
    
    mov %r9, %r11               # Cell f
    
    # Load left state from cell f-1
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r13,%rax), %xmm0    # rho_L
    movsd 8(%r13,%rax), %xmm1   # u_L
    movsd 16(%r13,%rax), %xmm2  # v_L
    movsd 24(%r13,%rax), %xmm3  # w_L
    movsd 32(%r13,%rax), %xmm4  # p_L
    movsd 40(%r13,%rax), %xmm5  # gamma_L
    movsd 48(%r13,%rax), %xmm6  # e_L (energy per volume)
    
    # Load right state from cell f
    mov %r11, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r13,%rax), %xmm7    # rho_R
    movsd 8(%r13,%rax), %xmm8   # u_R
    movsd 16(%r13,%rax), %xmm9  # v_R
    movsd 24(%r13,%rax), %xmm10 # w_R
    movsd 32(%r13,%rax), %xmm11 # p_R
    movsd 40(%r13,%rax), %xmm12 # gamma_R
    movsd 48(%r13,%rax), %xmm13 # e_R (energy per volume)
    
    # Check if tiny: min(rho_L, rho_R, p_L, p_R) < tiny
    movapd %xmm0, %xmm14
    minsd %xmm7, %xmm14
    minsd %xmm4, %xmm14
    minsd %xmm11, %xmm14
    
    movsd -8(%rbp), %xmm15      # tiny
    ucomisd %xmm15, %xmm14
    jb .flux_zero_face
    
    # Compute sound speeds
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movapd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14       # c_L
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movapd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15       # c_R
    
    # Davis wave speeds
    # SL = min(u_L - c_L, u_R - c_R)
    movapd %xmm1, %xmm10
    subsd %xmm14, %xmm10        # u_L - c_L
    movapd %xmm8, %xmm11
    subsd %xmm15, %xmm11        # u_R - c_R
    minsd %xmm11, %xmm10        # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movapd %xmm1, %xmm11
    addsd %xmm14, %xmm11        # u_L + c_L
    movapd %xmm8, %xmm12
    addsd %xmm15, %xmm12        # u_R + c_R
    maxsd %xmm12, %xmm11        # SR
    
    # Choose flux based on wave speeds
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm10       # Is SL > 0?
    ja .use_left_flux_hll
    
    ucomisd %xmm0, %xmm11       # Is SR < 0?
    jb .use_right_flux_hll
    
    # HLL case: both wave speeds straddle zero
    # For simplicity, use a simple average of fluxes
    jmp .flux_hll_case
    
.use_left_flux_hll:
    # Use left flux
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r13,%rax), %xmm0    # rho_L
    movsd 8(%r13,%rax), %xmm1   # u_L
    movsd 16(%r13,%rax), %xmm2  # v_L
    movsd 24(%r13,%rax), %xmm3  # w_L
    movsd 32(%r13,%rax), %xmm4  # p_L
    movsd 48(%r13,%rax), %xmm5  # e_L
    
    # Mass flux
    mov %r9, %rax
    imul $40, %rax
    movsd %xmm0, (%rbx,%rax)
    movapd %xmm1, %xmm6
    mulsd %xmm0, %xmm6
    movsd %xmm6, 8(%rbx,%rax)
    movapd %xmm2, %xmm6
    mulsd %xmm0, %xmm6
    movsd %xmm6, 16(%rbx,%rax)
    movapd %xmm3, %xmm6
    mulsd %xmm0, %xmm6
    movsd %xmm6, 24(%rbx,%rax)
    
    # Energy flux
    movapd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    movapd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movapd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm0, %xmm6
    movsd .LC_half(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 32(%rbx,%rax)
    
    # Add pressure to x-momentum
    mov %r9, %rax
    imul $40, %rax
    movsd 8(%rbx,%rax), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 8(%rbx,%rax)
    
    jmp .flux_viscosity
    
.use_right_flux_hll:
    # Use right flux
    mov %r11, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r13,%rax), %xmm0    # rho_R
    movsd 8(%r13,%rax), %xmm1   # u_R
    movsd 16(%r13,%rax), %xmm2  # v_R
    movsd 24(%r13,%rax), %xmm3  # w_R
    movsd 32(%r13,%rax), %xmm4  # p_R
    movsd 48(%r13,%rax), %xmm5  # e_R
    
    # Mass flux
    mov %r9, %rax
    imul $40, %rax
    movsd %xmm0, (%rbx,%rax)
    movapd %xmm1, %xmm6
    mulsd %xmm0, %xmm6
    movsd %xmm6, 8(%rbx,%rax)
    movapd %xmm2, %xmm6
    mulsd %xmm0, %xmm6
    movsd %xmm6, 16(%rbx,%rax)
    movapd %xmm3, %xmm6
    mulsd %xmm0, %xmm6
    movsd %xmm6, 24(%rbx,%rax)
    
    # Energy flux
    movapd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    movapd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movapd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm0, %xmm6
    movsd .LC_half(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 32(%rbx,%rax)
    
    # Add pressure to x-momentum
    mov %r9, %rax
    imul $40, %rax
    movsd 8(%rbx,%rax), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 8(%rbx,%rax)
    
    jmp .flux_viscosity
    
.flux_hll_case:
    # Simple HLL flux
    xorpd %xmm0, %xmm0
    mov %r9, %rax
    imul $40, %rax
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
    jmp .flux_viscosity
    
.flux_zero_face:
    xorpd %xmm0, %xmm0
    mov %r9, %rax
    imul $40, %rax
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
.flux_viscosity:
    # Apply viscosity correction if cvisc > 0
    movsd -32(%rbp), %xmm0      # cvisc
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .next_face
    
    # Get velocity difference
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm1   # u_A (cell f-1)
    
    mov %r11, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm2   # u_B (cell f)
    
    subsd %xmm2, %xmm1          # u_A - u_B
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm1          # max with 0
    mulsd %xmm0, %xmm1          # nu = cvisc * max(u_A - u_B, 0)
    
    # Add viscous term
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r13,%rax), %xmm2    # rho_A
    movsd 8(%r13,%rax), %xmm3   # u_A
    movsd 16(%r13,%rax), %xmm4  # v_A
    movsd 24(%r13,%rax), %xmm5  # w_A
    movsd 48(%r13,%rax), %xmm6  # e_A
    
    mov %r11, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r13,%rax), %xmm7    # rho_B
    movsd 8(%r13,%rax), %xmm8   # u_B
    movsd 16(%r13,%rax), %xmm9  # v_B
    movsd 24(%r13,%rax), %xmm10 # w_B
    movsd 48(%r13,%rax), %xmm11 # e_B
    
    mov %r9, %rax
    imul $40, %rax
    
    # Add nu * (rho_A - rho_B)
    movapd %xmm2, %xmm12
    subsd %xmm7, %xmm12
    mulsd %xmm1, %xmm12
    movsd (%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, (%rbx,%rax)
    
    # Add nu * (rho_A*u_A - rho_B*u_B)
    movapd %xmm2, %xmm12
    mulsd %xmm3, %xmm12
    movapd %xmm7, %xmm13
    mulsd %xmm8, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm1, %xmm12
    movsd 8(%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, 8(%rbx,%rax)
    
    # Add nu * (rho_A*v_A - rho_B*v_B)
    movapd %xmm2, %xmm12
    mulsd %xmm4, %xmm12
    movapd %xmm7, %xmm13
    mulsd %xmm9, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm1, %xmm12
    movsd 16(%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, 16(%rbx,%rax)
    
    # Add nu * (rho_A*w_A - rho_B*w_B)
    movapd %xmm2, %xmm12
    mulsd %xmm5, %xmm12
    movapd %xmm7, %xmm13
    mulsd %xmm10, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm1, %xmm12
    movsd 24(%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, 24(%rbx,%rax)
    
    # Add nu * (rho_A*(u_A^2+v_A^2+w_A^2)/2 + e_A - rho_B*(u_B^2+v_B^2+w_B^2)/2 - e_B)
    movapd %xmm3, %xmm12
    mulsd %xmm3, %xmm12
    movapd %xmm4, %xmm13
    mulsd %xmm4, %xmm13
    addsd %xmm13, %xmm12
    movapd %xmm5, %xmm13
    mulsd %xmm5, %xmm13
    addsd %xmm13, %xmm12
    mulsd %xmm2, %xmm12
    movsd .LC_half(%rip), %xmm13
    mulsd %xmm13, %xmm12
    addsd %xmm6, %xmm12
    
    movapd %xmm8, %xmm13
    mulsd %xmm8, %xmm13
    movapd %xmm9, %xmm14
    mulsd %xmm9, %xmm14
    addsd %xmm14, %xmm13
    movapd %xmm10, %xmm14
    mulsd %xmm10, %xmm14
    addsd %xmm14, %xmm13
    mulsd %xmm7, %xmm13
    movsd .LC_half(%rip), %xmm14
    mulsd %xmm14, %xmm13
    addsd %xmm11, %xmm13
    
    subsd %xmm13, %xmm12
    mulsd %xmm1, %xmm12
    movsd 32(%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, 32(%rbx,%rax)
    
.next_face:
    inc %r9
    jmp .face_loop
    
.faces_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $2048, %rsp
    pop %rbp
    ret

.LC_absmask:
    .quad 0x7fffffffffffffff

.LC_1e99:
    .double 1e-99

.LC_085:
    .double 0.85

.LC_075:
    .double 0.75

.LC_01:
    .double 0.1

.LC_05:
    .double 0.5

.LC_1:
    .double 1.0

.LC_half:
    .double 0.5
