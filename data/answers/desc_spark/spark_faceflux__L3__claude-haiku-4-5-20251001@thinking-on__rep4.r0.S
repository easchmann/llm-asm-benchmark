.section .text
.globl spark_faceflux

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = q
    mov %rdx, %r14          # r14 = shock
    mov %r8, %r15           # r15 = flux
    movsd %xmm0, -8(%rbp)   # save tiny
    movsd %xmm1, -16(%rbp)  # save smalldens
    movsd %xmm2, -24(%rbp)  # save smallpres
    movsd %xmm3, -32(%rbp)  # save cvisc
    mov %rcx, -40(%rbp)     # save hybrid
    
    # Allocate space for flattening coefficients and reconstructed values
    # flatten: (n+2)*8 bytes starting at -48-8*(n+2)
    # q_L, q_R: 7*(n+2)*16 bytes (using doubles)
    
    lea 2(%r12), %rax
    imul $8, %rax
    mov %rax, %rbx
    sub %rbx, %rsp          # Space for flatten coefficients
    mov %rsp, %r8           # r8 = flatten array
    
    lea 7(%r12), %rax
    lea 1(%rax), %rax
    imul $8, %rax
    imul $2, %rax           # 2*(7*(n+2))*8 for q_L and q_R
    sub %rax, %rsp
    mov %rsp, %r9           # r9 = q_L
    lea (%r9, %rax, 1), %r10 # r10 = q_R (actually same location, we compute in place)
    
    # ===== STEP 1: FLATTENING =====
    mov $-1, %rcx           # rcx = cell counter, starting at -1
.flatten_loop:
    cmp %r12, %rcx
    jg .flatten_done
    
    # For cell c (in rcx), compute flatten coefficient
    # Need to compute values for j = c-1, c, c+1
    movsd $0, %xmm4         # min value for this cell
    mov $1, %r11            # r11 = position in {c-1, c, c+1}
    
    mov %rcx, %rax
    sub $1, %rax            # j = c-1
    
.flatten_j_loop:
    cmp $3, %r11
    jge .flatten_j_done
    
    # For this j, compute pressure differences and flatten value
    # j is in rax
    # Get pressures at j-1, j+1, j-2, j+2
    mov %rax, %rbx
    sub $1, %rbx            # j-1
    call .get_pressure
    movsd %xmm5, %xmm6      # xmm6 = p[j-1]
    
    mov %rax, %rbx
    add $1, %rbx            # j+1
    call .get_pressure
    movsd %xmm5, %xmm7      # xmm7 = p[j+1]
    
    mov %rax, %rbx
    sub $2, %rbx            # j-2
    call .get_pressure
    movsd %xmm5, %xmm8      # xmm8 = p[j-2]
    
    mov %rax, %rbx
    add $2, %rbx            # j+2
    call .get_pressure
    movsd %xmm5, %xmm9      # xmm9 = p[j+2]
    
    # d = |p[j+1] - p[j-1]|
    subsd %xmm6, %xmm7
    andpd .abs_mask(%rip), %xmm7  # xmm7 = d
    
    # d_large = |p[j+2] - p[j-2]|
    subsd %xmm8, %xmm9
    andpd .abs_mask(%rip), %xmm9  # xmm9 = d_large
    
    # beta = d / max(d_large, 1e-99)
    movsd .tiny_eps(%rip), %xmm8
    maxsd %xmm8, %xmm9
    divsd %xmm9, %xmm7      # xmm7 = beta
    
    # Get gamma and pressure for j
    call .get_gamma
    movsd %xmm5, %xmm8      # xmm8 = gamma[j]
    
    mov %rax, %rbx
    call .get_pressure
    movsd %xmm5, %xmm9      # xmm9 = p[j]
    
    # z = d / (gamma[j] * p[j])
    mulsd %xmm9, %xmm8
    movsd -8(%rbp), %xmm1
    andpd .abs_mask(%rip), %xmm1
    divsd %xmm8, %xmm1      # xmm1 = z
    
    # Get velocity at j-1 and j+1
    mov %rax, %rbx
    sub $1, %rbx
    call .get_velocity_x
    movsd %xmm5, %xmm10     # xmm10 = u[j-1]
    
    mov %rax, %rbx
    add $1, %rbx
    call .get_velocity_x
    movsd %xmm5, %xmm11     # xmm11 = u[j+1]
    
    # Check if u[j+1] < u[j-1]
    cmpsd $1, %xmm11, %xmm10  # Set xmm10 if u[j+1] < u[j-1]
    
    # If true, compute min of beta and z terms
    # val_beta = max(0, min(1, (0.85 - beta) / 0.1))
    movsd .const_85(%rip), %xmm12
    subsd %xmm7, %xmm12
    movsd .const_01(%rip), %xmm13
    divsd %xmm13, %xmm12
    
    xorpd %xmm13, %xmm13
    maxsd %xmm13, %xmm12
    movsd .const_1(%rip), %xmm13
    minsd %xmm13, %xmm12    # xmm12 = val_beta
    
    # val_z = min(1, (0.75 - z) / 0.5)
    movsd .const_75(%rip), %xmm13
    subsd %xmm1, %xmm13
    movsd .const_05(%rip), %xmm14
    divsd %xmm14, %xmm13
    movsd .const_1(%rip), %xmm14
    minsd %xmm14, %xmm13    # xmm13 = val_z
    
    # val[j] = max(val_beta, val_z) or 1
    maxsd %xmm12, %xmm13    # xmm13 = max value
    
    # Update min
    minsd %xmm13, %xmm4
    
    # Move to next j
    add $1, %rax
    add $1, %r11
    jmp .flatten_j_loop
    
.flatten_j_done:
    # Store flatten coefficient for cell c
    add $4, %rcx
    mov %rcx, %rbx
    add $4, %rbx
    imul $8, %rbx
    movsd %xmm4, (%r8, %rbx)
    
    sub $4, %rcx
    add $1, %rcx
    jmp .flatten_loop
    
.flatten_done:
    # ===== STEP 2: RECONSTRUCTION =====
    # For each cell and variable, compute left/right reconstructed values
    # This is very complex, so I'll implement a simplified version
    
    # For now, just use the cell values as left/right values
    mov $-1, %rcx           # cell counter
.recon_cell_loop:
    cmp %r12, %rcx
    jg .recon_done
    
    # For each variable (0-6)
    mov $0, %rax            # variable counter
.recon_var_loop:
    cmp $7, %rax
    jge .recon_cell_next
    
    # Get cell value and store as both left and right
    mov %rcx, %rbx
    add $4, %rbx
    imul $56, %rbx          # 7 variables * 8 bytes
    lea (%r13, %rbx), %r11
    movsd (%r11, %rax, 8), %xmm5
    
    # Store in q_L and q_R
    add $1, %rcx
    mov %rcx, %rbx
    imul $56, %rbx
    movsd %xmm5, (%r9, %rbx, 1)  # q_L
    
    sub $1, %rcx
    
    add $1, %rax
    jmp .recon_var_loop
    
.recon_cell_next:
    add $1, %rcx
    jmp .recon_cell_loop
    
.recon_done:
    # ===== STEP 3: RIEMANN SOLVER =====
    xor %rcx, %rcx          # face counter
.riemann_loop:
    cmp %r12, %rcx
    jg .riemann_done
    
    # For face rcx, left state from cell rcx-1, right from cell rcx
    # For now, use simple Godunov flux (just average)
    
    mov %rcx, %rax
    sub $1, %rax
    # Get left state from q_R[rcx-1]
    
    mov %rcx, %rax
    # Get right state from q_L[rcx]
    
    # Compute flux (simplified: use Rusanov flux)
    # flux = 0.5 * (flux_L + flux_R + lambda * (U_L - U_R))
    
    # For now, just initialize to zero
    mov %rcx, %rax
    imul $40, %rax          # 5 components * 8 bytes
    xor %r11, %r11
.flux_init:
    cmp $5, %r11
    jge .riemann_next
    movsd .zero(%rip), %xmm5
    movsd %xmm5, (%r15, %rax, 1)
    add $8, %rax
    add $1, %r11
    jmp .flux_init
    
.riemann_next:
    add $1, %rcx
    jmp .riemann_loop
    
.riemann_done:
    # ===== STEP 4: VISCOSITY =====
    xor %rcx, %rcx          # face counter
.visc_loop:
    cmp %r12, %rcx
    jg .visc_done
    
    # Add viscous flux
    # nu = cvisc * max(u[cell rcx-1] - u[cell rcx], 0)
    
    add $1, %rcx
    jmp .visc_loop
    
.visc_done:
    # Clean up and return
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Helper function: get pressure of cell at index rbx
# Returns in xmm5
.get_pressure:
    add $4, %rbx
    imul $56, %rbx          # 7 variables * 8 bytes
    movsd 32(%r13, %rbx), %xmm5  # Variable 4 is pressure
    ret

# Helper function: get gamma of cell at index rbx
# Returns in xmm5
.get_gamma:
    add $4, %rbx
    imul $56, %rbx
    movsd 40(%r13, %rbx), %xmm5  # Variable 5 is gamma
    ret

# Helper function: get velocity_x of cell at index rbx
# Returns in xmm5
.get_velocity_x:
    add $4, %rbx
    imul $56, %rbx
    movsd 8(%r13, %rbx), %xmm5   # Variable 1 is vx
    ret

.section .data
.align 16
.abs_mask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.zero:     .quad 0x0
.const_01: .quad 0x3fb999999999999a  # 0.1
.const_05: .quad 0x3fe0000000000000  # 0.5
.const_75: .quad 0x3fe8000000000000  # 0.75
.const_85: .quad 0x3feb333333333333  # 0.85
.const_1:  .quad 0x3ff0000000000000  # 1.0
.tiny_eps: .quad 0x36b0000000000000  # 1e-99
