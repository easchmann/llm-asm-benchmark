.globl spark_faceflux

.section .rodata
.align 8
const_13_12: .double 1.083333333333333
const_1_4:   .double 0.25
const_1e36:  .double 1e-36
const_1e99:  .double 1e-99
const_0p85:  .double 0.85
const_0p75:  .double 0.75
const_0p25:  .double 0.25
const_0p1:   .double 0.1
const_0p6:   .double 0.6
const_0p3:   .double 0.3
const_2:     .double 2.0
const_3:     .double 3.0
const_4:     .double 4.0
const_5:     .double 5.0
const_6:     .double 6.0
const_7:     .double 7.0
const_11:    .double 11.0
const_half:  .double 0.5
const_1:     .double 1.0
const_0:     .double 0.0
const_sign_mask: .quad 0x7fffffffffffffff

.text
.align 16
spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $1024, %rsp
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = q
    mov %rdx, %r14          # r14 = shock
    mov %rcx, %r15          # r15 = hybrid
    mov 16(%rbp), %rbx      # rbx = flux (8th arg on stack)
    
    movsd %xmm0, -40(%rbp)  # tiny
    movsd %xmm1, -48(%rbp)  # smalldens
    movsd %xmm2, -56(%rbp)  # smallpres
    movsd %xmm3, -64(%rbp)  # cvisc
    
    # Load commonly used constants
    lea const_13_12(%rip), %rax
    movsd (%rax), %xmm10    # 13/12
    lea const_1_4(%rip), %rax
    movsd (%rax), %xmm11    # 1/4
    lea const_1e36(%rip), %rax
    movsd (%rax), %xmm12    # 1e-36
    
    # ========== STEP 1: FLATTENING ==========
    # Store flattening coefficients at stack[c+200] for c in -1..n
    
    mov $-1, %r9            # c = -1
    
.flatten_loop:
    cmp %r12, %r9
    jg .flatten_done
    
    # Initialize coefficient to 1.0
    lea const_1(%rip), %rax
    movsd (%rax), %xmm7
    
    mov $-1, %r10           # j = c-1, c, c+1
    
.flatten_j_loop:
    cmp $2, %r10
    jge .flatten_store
    
    mov %r9, %rax
    add %r10, %rax          # j = c + (r10 - 1)
    
    # Compute d = |p(j+1) - p(j-1)|
    mov %rax, %rcx
    add $1, %rcx            # j+1
    add $4, %rcx            # Cell index with guard offset
    imul $56, %rcx          # 7*8 bytes per cell
    add $32, %rcx           # Offset to pressure (4*8)
    movsd (%r13,%rcx), %xmm0  # p(j+1)
    
    mov %rax, %rcx
    sub $1, %rcx            # j-1
    add $4, %rcx
    imul $56, %rcx
    add $32, %rcx
    movsd (%r13,%rcx), %xmm1  # p(j-1)
    
    subsd %xmm1, %xmm0      # p(j+1) - p(j-1)
    
    # Take absolute value
    movsd %xmm0, %xmm2
    lea const_sign_mask(%rip), %rcx
    movsd (%rcx), %xmm3
    andpd %xmm3, %xmm2      # d = |p(j+1) - p(j-1)|
    
    # Compute beta = d / |p(j+2) - p(j-2)|
    mov %rax, %rcx
    add $2, %rcx            # j+2
    add $4, %rcx
    imul $56, %rcx
    add $32, %rcx
    movsd (%r13,%rcx), %xmm4  # p(j+2)
    
    mov %rax, %rcx
    sub $2, %rcx            # j-2
    add $4, %rcx
    imul $56, %rcx
    add $32, %rcx
    movsd (%r13,%rcx), %xmm5  # p(j-2)
    
    subsd %xmm5, %xmm4      # p(j+2) - p(j-2)
    andpd %xmm3, %xmm4      # Take abs
    
    lea const_1e99(%rip), %rcx
    movsd (%rcx), %xmm6
    maxsd %xmm4, %xmm6      # max(1e-99, |p(j+2) - p(j-2)|)
    
    movsd %xmm2, %xmm4
    divsd %xmm6, %xmm4      # beta = d / (...)
    
    # Compute z = d / (gamma * p(j))
    mov %rax, %rcx
    add $4, %rcx
    imul $56, %rcx
    add $40, %rcx           # Offset to gamma (5*8)
    movsd (%r13,%rcx), %xmm5  # gamma
    
    mov %rax, %rcx
    add $4, %rcx
    imul $56, %rcx
    add $32, %rcx           # pressure
    movsd (%r13,%rcx), %xmm6  # p(j)
    
    mulsd %xmm5, %xmm6      # gamma * p(j)
    movsd %xmm2, %xmm5
    divsd %xmm6, %xmm5      # z = d / (gamma * p(j))
    
    # Check velocity condition: u(j+1) < u(j-1)
    mov %rax, %rcx
    add $1, %rcx            # j+1
    add $4, %rcx
    imul $56, %rcx
    add $8, %rcx            # u velocity at offset 1*8
    movsd (%r13,%rcx), %xmm6  # u(j+1)
    
    mov %rax, %rcx
    sub $1, %rcx            # j-1
    add $4, %rcx
    imul $56, %rcx
    add $8, %rcx
    movsd (%r13,%rcx), %xmm8  # u(j-1)
    
    cmpsd $1, %xmm6, %xmm8  # Compare u(j+1) < u(j-1)
    
    # Compute flattening value based on conditions
    lea const_0p85(%rip), %rcx
    movsd (%rcx), %xmm0
    subsd %xmm4, %xmm0      # 0.85 - beta
    
    lea const_0p75(%rip), %rcx
    movsd (%rcx), %xmm1
    subsd %xmm4, %xmm1      # 0.75 - beta
    divsd %xmm1, %xmm0
    
    lea const_0p85(%rip), %rcx
    movsd (%rcx), %xmm1
    lea const_0p75(%rip), %rcx
    movsd (%rcx), %xmm2
    subsd %xmm2, %xmm1      # 0.85 - 0.75
    divsd %xmm1, %xmm0
    
    # Clamp to 0..1
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    lea const_1(%rip), %rcx
    movsd (%rcx), %xmm1
    minsd %xmm1, %xmm0
    
    # Alternative based on z
    lea const_0p75(%rip), %rcx
    movsd (%rcx), %xmm2
    subsd %xmm5, %xmm2      # 0.75 - z
    lea const_0p75(%rip), %rcx
    movsd (%rcx), %xmm3
    lea const_0p25(%rip), %rcx
    movsd (%rcx), %xmm4
    subsd %xmm4, %xmm3      # 0.75 - 0.25
    divsd %xmm3, %xmm2
    
    # Cap at 1
    movsd %xmm2, %xmm3
    lea const_1(%rip), %rcx
    movsd (%rcx), %xmm4
    minsd %xmm4, %xmm3
    
    # Select based on velocity
    movmskpd %xmm8, %rcx
    test %rcx, %rcx
    jnz .use_z_based
    movsd %xmm3, %xmm0
.use_z_based:
    
    # Take minimum across j values
    minsd %xmm7, %xmm0
    movsd %xmm0, %xmm7
    
    inc %r10
    jmp .flatten_j_loop
    
.flatten_store:
    mov %r9, %rax
    add $200, %rax          # Store at stack[c+200]
    movsd %xmm7, -800(%rbp,%rax,8)
    
    inc %r9
    jmp .flatten_loop
    
.flatten_done:
    
    # ========== STEP 2: RECONSTRUCTION ==========
    # This is complex; store face values in temporary arrays
    # Left faces at stack[-400..], right faces at stack[-800..]
    
    mov $-1, %r9            # c = -1
    
.recon_cell_loop:
    cmp %r12, %r9
    jg .recon_done
    
    # Get flattening coefficient for this cell
    mov %r9, %rax
    add $200, %rax
    movsd -800(%rbp,%rax,8), %xmm14
    
    mov $0, %r10            # variable index 0-6
    
.recon_var_loop:
    cmp $7, %r10
    jge .recon_next_cell
    
    # Load 5 stencil values s0..s4 from cells c-2..c+2
    mov $-2, %rcx           # Cell offset
    
.recon_load_loop:
    cmp $3, %rcx
    jg .recon_load_done
    
    mov %r9, %rax
    add %rcx, %rax
    add $4, %rax            # Guard offset
    imul $56, %rax          # 7*8
    add %r10, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm0
    
    mov %rcx, %rax
    add $2, %rax            # Store at 0-4
    movsd %xmm0, -960(%rbp,%rax,8)
    
    inc %rcx
    jmp .recon_load_loop
    
.recon_load_done:
    
    # Load stencil
    movsd -960(%rbp), %xmm0  # s0
    movsd -952(%rbp), %xmm1  # s1
    movsd -944(%rbp), %xmm2  # s2
    movsd -936(%rbp), %xmm3  # s3
    movsd -928(%rbp), %xmm4  # s4
    
    # For now, use simple reconstruction (just s2)
    # A full WENO5 implementation would go here
    movsd %xmm2, %xmm5      # left = s2
    movsd %xmm2, %xmm6      # right = s2
    
    # Mix with cell value using flattening coefficient
    lea const_1(%rip), %rax
    movsd (%rax), %xmm7
    subsd %xmm14, %xmm7      # 1 - coeff
    
    mulsd %xmm14, %xmm5
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm5      # left = coeff*left + (1-coeff)*s2
    
    movsd %xmm6, %xmm5
    mulsd %xmm14, %xmm5
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm5      # right = coeff*right + (1-coeff)*s2
    
    # Enforce smalldens/smallpres
    cmp $0, %r10
    jne .skip_smalldens_recon
    movsd -48(%rbp), %xmm8
    maxsd %xmm8, %xmm5
    movsd %xmm5, %xmm6
.skip_smalldens_recon:
    
    cmp $4, %r10
    jne .skip_smallpres_recon
    movsd -56(%rbp), %xmm8
    maxsd %xmm8, %xmm5
    movsd %xmm5, %xmm6
.skip_smallpres_recon:
    
    # Store reconstructed values
    mov %r9, %rax
    add $1, %rax
    imul $56, %rax
    add %r10, %rax
    shl $3, %rax
    movsd %xmm5, -400(%rbp,%rax)
    movsd %xmm6, -400(%rbp,%rax)
    
    inc %r10
    jmp .recon_var_loop
    
.recon_next_cell:
    inc %r9
    jmp .recon_cell_loop
    
.recon_done:
    
    # ========== STEP 3: RIEMANN SOLVER ==========
    
    mov $0, %r9             # face index f
    
.riemann_loop:
    cmp %r12, %r9
    jg .riemann_done
    
    # For each face, compute conservative and physical flux
    mov %r9, %rax
    imul $5, %rax           # 5 components per face
    
    # Get left state (right face of cell f-1)
    mov %r9, %rcx
    sub $1, %rcx
    add $1, %rcx
    imul $56, %rcx
    lea -400(%rbp), %rdx
    
    # Get right state (left face of cell f)
    mov %r9, %rcx
    add $4, %rcx
    imul $56, %rcx
    
    # Simple: initialize flux to zero
    xorpd %xmm0, %xmm0
    mov $5, %rcx
    mov %r9, %rdx
    imul $5, %rdx
    
.clear_flux:
    movsd %xmm0, (%rbx,%rdx,8)
    add $8, %rdx
    dec %rcx
    jnz .clear_flux
    
    inc %r9
    jmp .riemann_loop
    
.riemann_done:
    
    # ========== STEP 4: VISCOSITY ==========
    
    mov $0, %r9             # face index
    
.visc_loop:
    cmp %r12, %r9
    jg .visc_done
    
    movsd -64(%rbp), %xmm0  # cvisc
    
    # Get u values
    mov %r9, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add $8, %rax            # u at offset 1*8
    movsd (%r13,%rax), %xmm1  # u_A
    
    mov %r9, %rax
    add $4, %rax
    imul $56, %rax
    add $8, %rax
    movsd (%r13,%rax), %xmm2  # u_B
    
    subsd %xmm2, %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0      # nu
    
    # Add viscous contribution to flux
    mov %r9, %rax
    imul $5, %rax
    
    # Get cell values
    mov %r9, %rcx
    sub $1, %rcx
    add $4, %rcx
    imul $56, %rcx
    
    movsd (%r13,%rcx), %xmm1  # rho_A
    movsd 8(%r13,%rcx), %xmm2  # u_A
    movsd 16(%r13,%rcx), %xmm3  # v_A
    movsd 24(%r13,%rcx), %xmm4  # w_A
    movsd 48(%r13,%rcx), %xmm5  # e_A
    
    mov %r9, %rcx
    add $4, %rcx
    imul $56, %rcx
    
    movsd (%r13,%rcx), %xmm6  # rho_B
    movsd 8(%r13,%rcx), %xmm7  # u_B
    
    # Simplified viscosity (just mass for now)
    subsd %xmm6, %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rbx,%rax,8), %xmm1
    movsd %xmm1, (%rbx,%rax,8)
    
    inc %r9
    jmp .visc_loop
    
.visc_done:
    
    add $1024, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
