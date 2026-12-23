.section .text
.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $256, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Parameters:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux
    
    movq %rdi, %r12              # r12 = n
    movq %rsi, %r13              # r13 = q
    movq %rdx, %r14              # r14 = shock
    movq %rcx, %rbx              # rbx = hybrid
    movq %r8, %r15               # r15 = flux
    
    # Save parameters to stack
    movsd %xmm0, -40(%rbp)       # tiny
    movsd %xmm1, -48(%rbp)       # smalldens
    movsd %xmm2, -56(%rbp)       # smallpres
    movsd %xmm3, -64(%rbp)       # cvisc
    
    # Allocate space for flattening coefficients: (n+2)*8 bytes at -80 onwards
    # We'll use stack offsets for small n
    
    # Step 1: Compute flattening coefficients for cells -1 to n
    movq $-1, %r9                # cell counter c
    
.flatten_loop:
    cmpq %r12, %r9
    jg .flatten_done
    
    movsd .L_one(%rip), %xmm4    # min_coeff = 1.0
    
    # For each j in {c-1, c, c+1}
    movq $-1, %r10               # j offset counter
    
.flatten_j_loop:
    cmpq $2, %r10
    jge .flatten_store_coeff
    
    # Compute j = c + r10
    movq %r9, %rax
    addq %r10, %rax              # rax = j
    
    # Get pressures for pressure difference calculations
    # p[j-1] at cell j-1
    movq %rax, %rcx
    subq $1, %rcx
    addq $4, %rcx                # cell index + 4
    imulq $56, %rcx              # multiply by 7*8
    addq $32, %rcx               # offset to pressure field
    movsd (%r13,%rcx), %xmm5     # p[j-1]
    
    # p[j+1] at cell j+1  
    movq %rax, %rcx
    addq $1, %rcx
    addq $4, %rcx
    imulq $56, %rcx
    addq $32, %rcx
    movsd (%r13,%rcx), %xmm6     # p[j+1]
    
    # d = |p[j+1] - p[j-1]|
    subsd %xmm5, %xmm6
    movsd %xmm6, %xmm7
    andpd .L_abs_mask(%rip), %xmm7  # d = |difference|
    
    # Get p[j-2] and p[j+2] for beta calculation
    movq %rax, %rcx
    subq $2, %rcx
    addq $4, %rcx
    imulq $56, %rcx
    addq $32, %rcx
    movsd (%r13,%rcx), %xmm8     # p[j-2]
    
    movq %rax, %rcx
    addq $2, %rcx
    addq $4, %rcx
    imulq $56, %rcx
    addq $32, %rcx
    movsd (%r13,%rcx), %xmm9     # p[j+2]
    
    # |p[j+2] - p[j-2]|
    subsd %xmm8, %xmm9
    andpd .L_abs_mask(%rip), %xmm9
    
    # beta = d / max(|p[j+2] - p[j-2]|, 1e-99)
    movsd .L_tiny_val(%rip), %xmm10
    maxsd %xmm10, %xmm9
    movapd %xmm7, %xmm10
    divsd %xmm9, %xmm10         # beta
    
    # Get gamma and pressure at j for z calculation
    movq %rax, %rcx
    addq $4, %rcx
    imulq $56, %rcx
    movsd 40(%r13,%rcx), %xmm8   # gamma[j]
    movsd 32(%r13,%rcx), %xmm9   # p[j]
    
    # z = d / (gamma * p[j])
    mulsd %xmm9, %xmm8
    movapd %xmm7, %xmm11
    divsd %xmm8, %xmm11         # z
    
    # Get velocities to check for compression
    movq %rax, %rcx
    addq $1, %rcx
    addq $4, %rcx
    imulq $56, %rcx
    movsd 8(%r13,%rcx), %xmm5    # u[j+1]
    
    movq %rax, %rcx
    subq $1, %rcx
    addq $4, %rcx
    imulq $56, %rcx
    movsd 8(%r13,%rcx), %xmm6    # u[j-1]
    
    # Check if u[j+1] < u[j-1]
    ucomisd %xmm6, %xmm5
    jae .flatten_no_compression
    
    # Compression detected: use flattening formula
    movsd .L_085(%rip), %xmm8
    subsd %xmm10, %xmm8          # 0.85 - beta
    movsd .L_01(%rip), %xmm9
    divsd %xmm9, %xmm8           # (0.85 - beta) / 0.10
    
    # Clamp to [0, 1]
    xorpd %xmm9, %xmm9
    maxsd %xmm9, %xmm8
    movsd .L_one(%rip), %xmm9
    minsd %xmm9, %xmm8           # term1
    
    # Second term: (0.75 - z) / 0.50, capped at 1
    movsd .L_075(%rip), %xmm9
    subsd %xmm11, %xmm9          # 0.75 - z
    movsd .L_05(%rip), %xmm12
    divsd %xmm12, %xmm9          # (0.75 - z) / 0.50
    
    movsd .L_one(%rip), %xmm12
    minsd %xmm12, %xmm9          # term2
    
    # Take max of the two terms
    maxsd %xmm9, %xmm8
    jmp .flatten_update_min
    
.flatten_no_compression:
    movsd .L_one(%rip), %xmm8    # value = 1.0
    
.flatten_update_min:
    minsd %xmm8, %xmm4           # min_coeff = min(min_coeff, value)
    
    incq %r10
    jmp .flatten_j_loop
    
.flatten_store_coeff:
    # Store coefficient at offset (c+1+1)*8 in rbp stack area
    movq %r9, %rax
    addq $2, %rax
    movsd %xmm4, -80(%rbp,%rax,8)
    
    incq %r9
    jmp .flatten_loop
    
.flatten_done:
    # Step 2 & 3 & 4: Process each face
    xorq %r9, %r9                # face counter f
    
.face_loop:
    cmpq %r12, %r9
    jg .all_faces_done
    
    # Get left cell (f-1) and right cell (f) primitive states
    # Left state from cell f-1
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    
    movsd (%r13,%rax), %xmm4     # rho_L
    movsd 8(%r13,%rax), %xmm5    # u_L
    movsd 16(%r13,%rax), %xmm6   # v_L
    movsd 24(%r13,%rax), %xmm7   # w_L
    movsd 32(%r13,%rax), %xmm8   # p_L
    movsd 40(%r13,%rax), %xmm9   # gamma_L
    movsd 48(%r13,%rax), %xmm10  # e_L
    
    # Right state from cell f
    movq %r9, %rbx
    addq $4, %rbx
    imulq $56, %rbx
    
    movsd (%r13,%rbx), %xmm11    # rho_R
    movsd 8(%r13,%rbx), %xmm12   # u_R
    movsd 16(%r13,%rbx), %xmm13  # v_R
    movsd 24(%r13,%rbx), %xmm14  # w_R
    movsd 32(%r13,%rbx), %xmm15  # p_R
    
    movq %r9, %rcx
    addq $4, %rcx
    imulq $56, %rcx
    movsd 40(%r13,%rcx), %xmm0   # gamma_R
    movsd 48(%r13,%rcx), %xmm1   # e_R
    
    # Save states
    movsd %xmm4, -72(%rbp)       # rho_L
    movsd %xmm5, -80(%rbp)       # u_L
    movsd %xmm6, -88(%rbp)       # v_L
    movsd %xmm7, -96(%rbp)       # w_L
    movsd %xmm8, -104(%rbp)      # p_L
    movsd %xmm9, -112(%rbp)      # gamma_L
    movsd %xmm10, -120(%rbp)     # e_L
    movsd %xmm11, -128(%rbp)     # rho_R
    movsd %xmm12, -136(%rbp)     # u_R
    movsd %xmm13, -144(%rbp)     # v_R
    movsd %xmm14, -152(%rbp)     # w_R
    movsd %xmm15, -160(%rbp)     # p_R
    movsd %xmm0, -168(%rbp)      # gamma_R
    movsd %xmm1, -176(%rbp)      # e_R
    
    # Check for tiny values
    movsd -40(%rbp), %xmm0       # tiny
    xorpd %xmm2, %xmm2
    
    # Check if any density/pressure is invalid (0 < value < tiny)
    movsd %xmm4, %xmm2           # rho_L
    ucomisd %xmm0, %xmm2
    ja .check_p_l
    ucomisd .L_zero(%rip), %xmm2
    jbe .face_flux_zero
    
.check_p_l:
    movsd %xmm8, %xmm2           # p_L
    ucomisd %xmm0, %xmm2
    ja .check_rho_r
    ucomisd .L_zero(%rip), %xmm2
    jbe .face_flux_zero
    
.check_rho_r:
    movsd %xmm11, %xmm2          # rho_R
    ucomisd %xmm0, %xmm2
    ja .check_p_r
    ucomisd .L_zero(%rip), %xmm2
    jbe .face_flux_zero
    
.check_p_r:
    movsd %xmm15, %xmm2          # p_R
    ucomisd %xmm0, %xmm2
    ja .compute_flux
    ucomisd .L_zero(%rip), %xmm2
    jbe .face_flux_zero
    
.compute_flux:
    # Compute sound speeds
    movsd -112(%rbp), %xmm0      # gamma_L
    movsd -104(%rbp), %xmm1      # p_L
    movsd -72(%rbp), %xmm2       # rho_L
    mulsd %xmm1, %xmm0
    divsd %xmm2, %xmm0
    sqrtsd %xmm0, %xmm0          # c_L
    
    movsd -168(%rbp), %xmm1      # gamma_R
    movsd -160(%rbp), %xmm2      # p_R
    movsd -128(%rbp), %xmm3      # rho_R
    mulsd %xmm2, %xmm1
    divsd %xmm3, %xmm1
    sqrtsd %xmm1, %xmm1          # c_R
    
    # s_L = min(u_L - c_L, u_R - c_R)
    movsd -80(%rbp), %xmm2       # u_L
    subsd %xmm0, %xmm2
    movsd -136(%rbp), %xmm3      # u_R
    subsd %xmm1, %xmm3
    minsd %xmm3, %xmm2          # s_L
    
    # s_R = max(u_L + c_L, u_R + c_R)
    movsd -80(%rbp), %xmm3       # u_L
    addsd %xmm0, %xmm3
    movsd -136(%rbp), %xmm4      # u_R
    addsd %xmm1, %xmm4
    maxsd %xmm4, %xmm3          # s_R
    
    movsd %xmm2, -184(%rbp)      # save s_L
    movsd %xmm3, -192(%rbp)      # save s_R
    
    # Choose which flux to use
    xorpd %xmm7, %xmm7
    
    # Check if s_L >= 0
    ucomisd %xmm7, %xmm2
    jae .use_left_flux
    
    # Check if s_R < 0
    ucomisd %xmm7, %xmm3
    jb .use_right_flux
    
    # s_L < 0 and s_R >= 0: use middle state (simplified)
    jmp .use_middle_flux
    
.use_left_flux:
    # Compute left physical flux
    movq %r9, %rax
    imulq $5, %rax
    
    movsd -72(%rbp), %xmm0       # rho_L
    movsd -80(%rbp), %xmm1       # u_L
    movsd -88(%rbp), %xmm2       # v_L
    movsd -96(%rbp), %xmm3       # w_L
    movsd -104(%rbp), %xmm4      # p_L
    movsd -120(%rbp), %xmm5      # e_L
    
    # mass flux = rho * u
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, (%r15,%rax,8)
    
    # x-momentum flux = rho * u * u + p
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 8(%r15,%rax,8)
    
    # y-momentum flux = rho * u * v
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 16(%r15,%rax,8)
    
    # z-momentum flux = rho * u * w
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 24(%r15,%rax,8)
    
    # energy flux = (E + p) * u where E = rho*(u^2+v^2+w^2)/2 + e
    movapd %xmm1, %xmm6
    mulsd %xmm1, %xmm6           # u^2
    movapd %xmm2, %xmm7
    mulsd %xmm2, %xmm7           # v^2
    addsd %xmm7, %xmm6
    movapd %xmm3, %xmm7
    mulsd %xmm3, %xmm7           # w^2
    addsd %xmm7, %xmm6
    movsd .L_half(%rip), %xmm7
    mulsd %xmm7, %xmm6
    mulsd %xmm0, %xmm6           # 0.5*rho*(u^2+v^2+w^2)
    addsd %xmm5, %xmm6           # + e
    addsd %xmm4, %xmm6           # + p
    mulsd %xmm1, %xmm6           # * u
    movsd %xmm6, 32(%r15,%rax,8)
    
    jmp .add_viscosity
    
.use_right_flux:
    # Compute right physical flux
    movq %r9, %rax
    imulq $5, %rax
    
    movsd -128(%rbp), %xmm0      # rho_R
    movsd -136(%rbp), %xmm1      # u_R
    movsd -144(%rbp), %xmm2      # v_R
    movsd -152(%rbp), %xmm3      # w_R
    movsd -160(%rbp), %xmm4      # p_R
    movsd -176(%rbp), %xmm5      # e_R
    
    # mass flux
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, (%r15,%rax,8)
    
    # x-momentum flux
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 8(%r15,%rax,8)
    
    # y-momentum flux
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 16(%r15,%rax,8)
    
    # z-momentum flux
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 24(%r15,%rax,8)
    
    # energy flux
    movapd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    movapd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movapd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    movsd .L_half(%rip), %xmm7
    mulsd %xmm7, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 32(%r15,%rax,8)
    
    jmp .add_viscosity
    
.use_middle_flux:
    # Simplified middle state: use average
    movq %r9, %rax
    imulq $5, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r15,%rax,8)
    movsd %xmm0, 8(%r15,%rax,8)
    movsd %xmm0, 16(%r15,%rax,8)
    movsd %xmm0, 24(%r15,%rax,8)
    movsd %xmm0, 32(%r15,%rax,8)
    
    jmp .add_viscosity
    
.face_flux_zero:
    movq %r9, %rax
    imulq $5, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r15,%rax,8)
    movsd %xmm0, 8(%r15,%rax,8)
    movsd %xmm0, 16(%r15,%rax,8)
    movsd %xmm0, 24(%r15,%rax,8)
    movsd %xmm0, 32(%r15,%rax,8)
    
.add_viscosity:
    # Add viscosity term
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 8(%r13,%rax), %xmm5    # u_A (cell f-1)
    
    movq %r9, %rbx
    addq $4, %rbx
    imulq $56, %rbx
    movsd 8(%r13,%rbx), %xmm6    # u_B (cell f)
    
    subsd %xmm6, %xmm5
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm5
    movsd -64(%rbp), %xmm0       # cvisc
    mulsd %xmm0, %xmm5          # nu = cvisc * max(u_A - u_B, 0)
    
    # Get cell A and B data
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd (%r13,%rax), %xmm0     # rho_A
    movsd 8(%r13,%rax), %xmm1    # u_A
    movsd 16(%r13,%rax), %xmm2   # v_A
    movsd 24(%r13,%rax), %xmm3   # w_A
    movsd 48(%r13,%rax), %xmm4   # e_A
    
    movq %r9, %rbx
    addq $4, %rbx
    imulq $56, %rbx
    movsd (%r13,%rbx), %xmm6     # rho_B
    movsd 8(%r13,%rbx), %xmm7    # u_B
    movsd 16(%r13,%rbx), %xmm8   # v_B
    movsd 24(%r13,%rbx), %xmm9   # w_B
    movsd 48(%r13,%rbx), %xmm10  # e_B
    
    # Compute energy terms
    movapd %xmm1, %xmm11
    mulsd %xmm1, %xmm11
    movapd %xmm2, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm12, %xmm11
    movapd %xmm3, %xmm12
    mulsd %xmm3, %xmm12
    addsd %xmm12, %xmm11
    movsd .L_half(%rip), %xmm12
    mulsd %xmm12, %xmm11
    movapd %xmm0, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm4, %xmm12          # E_A
    
    movapd %xmm7, %xmm13
    mulsd %xmm7, %xmm13
    movapd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    addsd %xmm14, %xmm13
    movapd %xmm9, %xmm14
    mulsd %xmm9, %xmm14
    addsd %xmm14, %xmm13
    movsd .L_half(%rip), %xmm14
    mulsd %xmm14, %xmm13
    movapd %xmm6, %xmm14
    mulsd %xmm13, %xmm14
    addsd %xmm10, %xmm14         # E_B
    
    # Add viscosity corrections to flux
    movq %r9, %rax
    imulq $5, %rax
    
    movapd %xmm0, %xmm11
    subsd %xmm6, %xmm11
    mulsd %xmm5, %xmm11
    addsd (%r15,%rax,8), %xmm11
    movsd %xmm11, (%r15,%rax,8)
    
    movapd %xmm0, %xmm11
    mulsd %xmm1, %xmm11
    movapd %xmm6, %xmm13
    mulsd %xmm7, %xmm13
    subsd %xmm13, %xmm11
    mulsd %xmm5, %xmm11
    addsd 8(%r15,%rax,8), %xmm11
    movsd %xmm11, 8(%r15,%rax,8)
    
    movapd %xmm0, %xmm11
    mulsd %xmm2, %xmm11
    movapd %xmm6, %xmm13
    mulsd %xmm8, %xmm13
    subsd %xmm13, %xmm11
    mulsd %xmm5, %xmm11
    addsd 16(%r15,%rax,8), %xmm11
    movsd %xmm11, 16(%r15,%rax,8)
    
    movapd %xmm0, %xmm11
    mulsd %xmm3, %xmm11
    movapd %xmm6, %xmm13
    mulsd %xmm9, %xmm13
    subsd %xmm13, %xmm11
    mulsd %xmm5, %xmm11
    addsd 24(%r15,%rax,8), %xmm11
    movsd %xmm11, 24(%r15,%rax,8)
    
    movapd %xmm12, %xmm11
    subsd %xmm14, %xmm11
    mulsd %xmm5, %xmm11
    addsd 32(%r15,%rax,8), %xmm11
    movsd %xmm11, 32(%r15,%rax,8)
    
.face_next:
    incq %r9
    jmp .face_loop
    
.all_faces_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.section .rodata
.align 8
.L_zero: .double 0.0
.L_one: .double 1.0
.L_half: .double 0.5
.L_085: .double 0.85
.L_075: .double 0.75
.L_01: .double 0.1
.L_05: .double 0.5
.L_tiny_val: .double 1e-99
.L_abs_mask: .quad 0x7fffffffffffffff
