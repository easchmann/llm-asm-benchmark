.text
.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12         # r12 = n
    movq %rsi, %r13         # r13 = q
    movq %rdx, %r14         # r14 = shock
    movq %rcx, %r15         # r15 = hybrid
    movq %r8, %rbx          # rbx = flux
    
    # Store FP parameters on stack
    movsd %xmm0, -48(%rbp)  # tiny
    movsd %xmm1, -56(%rbp)  # smalldens
    movsd %xmm2, -64(%rbp)  # smallpres
    movsd %xmm3, -72(%rbp)  # cvisc
    
    # Allocate temp arrays: flat (n+2)*8 + left (n+2)*56 + right (n+2)*56
    movq %r12, %rax
    addq $2, %rax
    imulq $120, %rax
    subq %rax, %rsp
    
    movq %rsp, %rcx         # rcx = flat array
    
    movq %r12, %rax
    addq $2, %rax
    imulq $8, %rax
    movq %rcx, %r9
    addq %rax, %r9          # r9 = left array
    
    movq %r12, %rax
    addq $2, %rax
    imulq $56, %rax
    movq %r9, %r10
    addq %rax, %r10         # r10 = right array
    
    # ===== STEP 1: Flattening Coefficients =====
    movq $-1, %rdi
.L_flat_loop:
    cmpq %r12, %rdi
    jg .L_flat_done
    
    movsd .Lc_1(%rip), %xmm4
    movq $-1, %rsi
    
.L_flat_j_loop:
    cmpq $2, %rsi            # Changed from $1 to $2 for correct loop count
    jge .L_flat_j_done
    
    # Load pressures p[j-1], p[j+1], p[j-2], p[j+2]
    movq %rdi, %rax
    addq %rsi, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13,%rax), %xmm5  # p[j-1]
    
    movq %rdi, %rax
    addq %rsi, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13,%rax), %xmm6  # p[j+1]
    
    movq %rdi, %rax
    addq %rsi, %rax
    subq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13,%rax), %xmm7  # p[j-2]
    
    movq %rdi, %rax
    addq %rsi, %rax
    addq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13,%rax), %xmm8  # p[j+2]
    
    # d1 = |p[j+1] - p[j-1]|
    movapd %xmm6, %xmm0
    subsd %xmm5, %xmm0
    andpd .Lc_absmask(%rip), %xmm0
    
    # d2 = |p[j+2] - p[j-2]|
    movapd %xmm8, %xmm1
    subsd %xmm7, %xmm1
    andpd .Lc_absmask(%rip), %xmm1
    
    # beta = d1 / max(d2, 1e-99)
    movsd .Lc_1e99(%rip), %xmm2
    maxsd %xmm1, %xmm2
    movapd %xmm0, %xmm3
    divsd %xmm2, %xmm3
    
    # z = d1 / (gamma[j] * p[j])
    movq %rdi, %rax
    addq %rsi, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $40, %rax
    movsd (%r13,%rax), %xmm2  # gamma[j]
    movq %rdi, %rax
    addq %rsi, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13,%rax), %xmm1  # p[j]
    mulsd %xmm1, %xmm2
    movapd %xmm0, %xmm1
    divsd %xmm2, %xmm1
    
    # g computation
    movsd .Lc_0p85(%rip), %xmm2
    subsd %xmm3, %xmm2
    movsd .Lc_0p10(%rip), %xmm3
    divsd %xmm3, %xmm2
    maxsd .Lc_0(%rip), %xmm2
    minsd .Lc_1(%rip), %xmm2
    
    # Load u[j-1] and u[j+1] for shock detection
    movq %rdi, %rax
    addq %rsi, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $8, %rax
    movsd (%r13,%rax), %xmm3  # u[j-1]
    
    movq %rdi, %rax
    addq %rsi, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $8, %rax
    movsd (%r13,%rax), %xmm5  # u[j+1]
    
    comisd %xmm3, %xmm5
    jae .L_flat_no_z_check
    
    # g = max(g, min(1, (0.75 - z) / 0.50))
    movsd .Lc_0p75(%rip), %xmm3
    subsd %xmm1, %xmm3
    movsd .Lc_0p50(%rip), %xmm5
    divsd %xmm5, %xmm3
    maxsd .Lc_0(%rip), %xmm3
    minsd .Lc_1(%rip), %xmm3
    maxsd %xmm3, %xmm2
    
.L_flat_no_z_check:
    minsd %xmm2, %xmm4
    incq %rsi
    jmp .L_flat_j_loop
    
.L_flat_j_done:
    movq %rdi, %rsi
    addq $1, %rsi
    imulq $8, %rsi
    movsd %xmm4, (%rcx,%rsi)
    
    incq %rdi
    jmp .L_flat_loop
    
.L_flat_done:
    
    # ===== STEP 2: WENO Reconstruction (simplified) =====
    movq $-1, %rdi
.L_recon_loop:
    cmpq %r12, %rdi
    jg .L_recon_done
    
    movq $0, %rsi
.L_recon_k_loop:
    cmpq $7, %rsi
    jge .L_recon_k_done
    
    # Simple centered reconstruction for now
    movq %rdi, %rax
    addq $4, %rax
    imulq $56, %rax
    movq %rsi, %rdx
    shlq $3, %rdx
    addq %rdx, %rax
    movsd (%r13,%rax), %xmm7
    shlq $-3, %rdx
    
    movq %rdi, %rax
    addq $1, %rax
    imulq $56, %rax
    movq %rsi, %rdx
    shlq $3, %rdx
    addq %rdx, %rax
    movsd %xmm7, (%r9,%rax)
    movsd %xmm7, (%r10,%rax)
    shlq $-3, %rdx
    
    incq %rsi
    jmp .L_recon_k_loop
    
.L_recon_k_done:
    incq %rdi
    jmp .L_recon_loop
    
.L_recon_done:
    
    # Apply pressure/density floors
    movq $-1, %rdi
.L_floor_loop:
    cmpq %r12, %rdi
    jg .L_floor_done
    
    movq %rdi, %rax
    addq $1, %rax
    imulq $56, %rax
    
    movsd (%r9,%rax), %xmm0
    maxsd -56(%rbp), %xmm0
    movsd %xmm0, (%r9,%rax)
    
    movsd (%r10,%rax), %xmm0
    maxsd -56(%rbp), %xmm0
    movsd %xmm0, (%r10,%rax)
    
    movsd 32(%r9,%rax), %xmm0
    maxsd -64(%rbp), %xmm0
    movsd %xmm0, 32(%r9,%rax)
    
    movsd 32(%r10,%rax), %xmm0
    maxsd -64(%rbp), %xmm0
    movsd %xmm0, 32(%r10,%rax)
    
    incq %rdi
    jmp .L_floor_loop
    
.L_floor_done:
    
    # ===== STEP 3 & 4: Riemann Solver and Fluxes =====
    movq $0, %rdi
.L_flux_loop:
    cmpq %r12, %rdi
    jg .L_flux_done
    
    # Get left state (right[f-1])
    movq %rdi, %rax
    imulq $56, %rax
    
    movsd (%r10,%rax), %xmm0  # rho_L
    movsd 8(%r10,%rax), %xmm1  # u_L
    movsd 16(%r10,%rax), %xmm2  # v_L
    movsd 24(%r10,%rax), %xmm3  # w_L
    movsd 32(%r10,%rax), %xmm4  # p_L
    movsd 40(%r10,%rax), %xmm5  # gamma_L
    movsd 48(%r10,%rax), %xmm6  # re_L
    
    # Get right state (left[f])
    movq %rdi, %rax
    addq $1, %rax
    imulq $56, %rax
    
    movsd (%r9,%rax), %xmm7  # rho_R
    movsd 8(%r9,%rax), %xmm8  # u_R
    movsd 32(%r9,%rax), %xmm9  # p_R
    
    # Check for tiny values
    movsd -48(%rbp), %xmm10  # tiny
    ucomisd %xmm10, %xmm0
    jb .L_set_zero_flux
    ucomisd %xmm10, %xmm7
    jb .L_set_zero_flux
    ucomisd %xmm10, %xmm4
    jb .L_set_zero_flux
    ucomisd %xmm10, %xmm9
    jb .L_set_zero_flux
    
    # Compute F_L flux
    movq %rdi, %rax
    imulq $40, %rax
    
    movapd %xmm0, %xmm11
    mulsd %xmm1, %xmm11  # rho_L * u_L
    
    movsd %xmm11, (%rbx,%rax)  # mass flux
    
    movapd %xmm11, %xmm12
    mulsd %xmm1, %xmm12
    addsd %xmm4, %xmm12
    movsd %xmm12, 8(%rbx,%rax)  # x-momentum flux
    
    movapd %xmm11, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, 16(%rbx,%rax)  # y-momentum flux
    
    movapd %xmm11, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm12, 24(%rbx,%rax)  # z-momentum flux
    
    # Energy flux
    movapd %xmm1, %xmm12
    mulsd %xmm1, %xmm12
    movapd %xmm2, %xmm13
    mulsd %xmm2, %xmm13
    addsd %xmm13, %xmm12
    movapd %xmm3, %xmm13
    mulsd %xmm3, %xmm13
    addsd %xmm13, %xmm12
    mulsd .Lc_0p5(%rip), %xmm12
    mulsd %xmm0, %xmm12
    addsd %xmm6, %xmm12
    addsd %xmm4, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, 32(%rbx,%rax)  # energy flux
    
    jmp .L_flux_next
    
.L_set_zero_flux:
    movq %rdi, %rax
    imulq $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
.L_flux_next:
    incq %rdi
    jmp .L_flux_loop
    
.L_flux_done:
    
    # Deallocate temporary arrays
    movq %r12, %rax
    addq $2, %rax
    imulq $120, %rax
    addq %rax, %rsp
    
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.Lc_0:          .double 0.0
.Lc_0p5:        .double 0.5
.Lc_1:          .double 1.0
.Lc_0p10:       .double 0.10
.Lc_0p25:       .double 0.25
.Lc_0p50:       .double 0.50
.Lc_0p75:       .double 0.75
.Lc_0p85:       .double 0.85
.Lc_1e99:       .double 1e-99
.Lc_13p12:      .double 1.083333333333333
.Lc_absmask:    .quad 0x7fffffffffffffff
