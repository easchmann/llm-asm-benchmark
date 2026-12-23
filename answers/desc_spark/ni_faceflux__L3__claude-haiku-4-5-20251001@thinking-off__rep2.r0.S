.section .text
.globl ni_faceflux

# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                   double tiny, double smalldens, double smallpres,
#                   double cvisc, double *flux)
# rdi = n
# rsi = q
# rdx = shock
# rcx = hybrid
# xmm0 = tiny
# xmm1 = smalldens
# xmm2 = smallpres
# xmm3 = cvisc
# r8 = flux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
    # Save parameters
    mov %rdi, %r12           # n
    mov %rsi, %r13           # q
    mov %rdx, %r14           # shock
    mov %rcx, %r15           # hybrid
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    mov %r8, %rbx            # flux
    
    # Pre-compute constants
    movsd .LC_13_12(%rip), %xmm4
    movsd .LC_1_4(%rip), %xmm5
    movsd .LC_1e_99(%rip), %xmm6
    movsd .LC_0p85(%rip), %xmm7
    movsd .LC_0p10(%rip), %xmm8
    
    # Initialize loop for flattening coefficients
    mov $-1, %rcx
    
.flattening_loop:
    cmp %r12, %rcx
    jg .flattening_done
    
    # Load cell values for pressure difference computation
    # c-2, c-1, c, c+1, c+2
    lea (%rcx, 3), %rax      # index + 3
    mov $7, %rdx
    imul %rdx, %rax          # multiply by 7 to get offset
    
    # Pressures at c-2, c-1, c, c+1, c+2 (index 4 in state)
    movsd 32(%r13, %rax, 1), %xmm9    # pressure at c (offset 32 from base)
    movsd -56(%r13, %rax, 1), %xmm10  # pressure at c-2
    movsd -28(%r13, %rax, 1), %xmm11  # pressure at c-1
    movsd 28(%r13, %rax, 1), %xmm12   # pressure at c+1
    movsd 84(%r13, %rax, 1), %xmm13   # pressure at c+2
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm12, %xmm0
    subsd %xmm11, %xmm0
    andpd .LC_abs_mask(%rip), %xmm0
    
    # p2m2 = |p[c+2] - p[c-2]|
    movsd %xmm13, %xmm1
    subsd %xmm10, %xmm1
    andpd .LC_abs_mask(%rip), %xmm1
    
    # b = d / max(p2m2, 1e-99)
    movsd %xmm6, %xmm2      # 1e-99
    maxsd %xmm1, %xmm2
    divsd %xmm2, %xmm0      # b = d / max(p2m2, 1e-99)
    
    # z = d / (gamma * p[c])
    movsd 40(%r13, %rax, 1), %xmm3   # gamma
    mulsd %xmm9, %xmm3
    movsd %xmm0, %xmm14     # save b
    movsd -8(%rbp), %xmm1   # reload tiny (not used, reuse for d)
    andpd .LC_abs_mask(%rip), %xmm0  # |d| already computed above
    divsd %xmm3, %xmm0      # z = d / (gamma * p[c])
    
    # u[c+1] < u[c]?
    movsd 8(%r13, %rax, 1), %xmm2    # u[c]
    movsd 36(%r13, %rax, 1), %xmm3   # u[c+1]
    cmpsd %xmm2, %xmm3
    
    # Compute flattening coefficient
    movsd %xmm14, %xmm1     # b
    movsd .LC_0p85(%rip), %xmm2
    subsd %xmm1, %xmm2      # 0.85 - b
    movsd .LC_0p10(%rip), %xmm3
    divsd %xmm3, %xmm2      # (0.85 - b) / 0.10
    maxsd .LC_zero(%rip), %xmm2
    movsd .LC_one(%rip), %xmm3
    minsd %xmm3, %xmm2      # clamp to [0,1]
    
    movsd .LC_0p75(%rip), %xmm4
    movsd %xmm0, %xmm5      # z
    subsd %xmm5, %xmm4      # 0.75 - z
    movsd .LC_0p50(%rip), %xmm5
    divsd %xmm5, %xmm4      # (0.75 - z) / 0.50
    minsd .LC_one(%rip), %xmm4
    maxsd %xmm2, %xmm4      # max of the two
    
    # Store flattening coefficient for this cell
    mov %rcx, %rdx
    add $1, %rdx             # c+1 offset in coefficient array
    movsd %xmm4, -128(%rbp, %rdx, 8)
    
    inc %rcx
    jmp .flattening_loop
    
.flattening_done:
    # Step 2: Reconstruction for each face
    mov $-1, %rcx
    
.reconstruction_loop:
    cmp %r12, %rcx
    jge .reconstruction_done
    
    # Reconstruct at cell c
    lea (%rcx, 3), %rax
    mov $7, %rdx
    imul %rdx, %rax
    
    # Loop over 7 variables
    mov $0, %r8d
    
.var_loop:
    cmp $7, %r8d
    jge .var_loop_done
    
    # Load s0..s4 (the variable in cells c-2..c+2)
    mov %rax, %r9
    sub $56, %r9
    add %r8d, %r9d          # c-2 + var
    movsd (%r13, %r9, 1), %xmm0    # s0
    
    mov %rax, %r9
    sub $28, %r9
    add %r8d, %r9d
    movsd (%r13, %r9, 1), %xmm1    # s1
    
    mov %rax, %r9
    add %r8d, %r9d
    movsd (%r13, %r9, 1), %xmm2    # s2
    
    mov %rax, %r9
    add $28, %r9
    add %r8d, %r9d
    movsd (%r13, %r9, 1), %xmm3    # s3
    
    mov %rax, %r9
    add $56, %r9
    add %r8d, %r9d
    movsd (%r13, %r9, 1), %xmm4    # s4
    
    # Compute smoothness indicators b1, b2, b3
    # b1 = 13/12 (s0 - 2s1 + s2)^2 + 1/4 (s0 - 4s1 + 3s2)^2
    movsd %xmm0, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC_two(%rip), %xmm6
    subsd %xmm6, %xmm5      # s0 - 2s1 + s2
    mulsd %xmm5, %xmm5      # (s0 - 2s1 + s2)^2
    mulsd .LC_13_12(%rip), %xmm5
    
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .LC_four(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd .LC_three(%rip), %xmm7
    addsd %xmm7, %xmm6      # s0 - 4s1 + 3s2
    mulsd %xmm6, %xmm6      # (s0 - 4s1 + 3s2)^2
    mulsd .LC_1_4(%rip), %xmm6
    addsd %xmm6, %xmm5      # b1
    
    # b2 = 13/12 (s1 - 2s2 + s3)^2 + 1/4 (s1 - s3)^2
    movsd %xmm1, %xmm6
    addsd %xmm3, %xmm6
    movsd %xmm2, %xmm7
    mulsd .LC_two(%rip), %xmm7
    subsd %xmm7, %xmm6      # s1 - 2s2 + s3
    mulsd %xmm6, %xmm6      # (s1 - 2s2 + s3)^2
    mulsd .LC_13_12(%rip), %xmm6
    
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7      # s1 - s3
    mulsd %xmm7, %xmm7      # (s1 - s3)^2
    mulsd .LC_1_4(%rip), %xmm7
    addsd %xmm7, %xmm6      # b2
    
    # b3 = 13/12 (s2 - 2s3 + s4)^2 + 1/4 (3s2 - 4s3 + s4)^2
    movsd %xmm2, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm3, %xmm8
    mulsd .LC_two(%rip), %xmm8
    subsd %xmm8, %xmm7      # s2 - 2s3 + s4
    mulsd %xmm7, %xmm7      # (s2 - 2s3 + s4)^2
    mulsd .LC_13_12(%rip), %xmm7
    
    movsd %xmm2, %xmm8
    mulsd .LC_three(%rip), %xmm8
    movsd %xmm3, %xmm9
    mulsd .LC_four(%rip), %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8      # 3s2 - 4s3 + s4
    mulsd %xmm8, %xmm8      # (3s2 - 4s3 + s4)^2
    mulsd .LC_1_4(%rip), %xmm8
    addsd %xmm8, %xmm7      # b3
    
    # tau = |b1 - b3|
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd .LC_abs_mask(%rip), %xmm8
    
    # c1 = 1 + tau / (b1 + 1e-36)
    movsd %xmm5, %xmm9
    addsd .LC_1e_36(%rip), %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    addsd .LC_one(%rip), %xmm10    # c1
    
    # c2 = 1 + tau / (b2 + 1e-36)
    movsd %xmm6, %xmm9
    addsd .LC_1e_36(%rip), %xmm9
    movsd %xmm8, %xmm11
    divsd %xmm9, %xmm11
    addsd .LC_one(%rip), %xmm11    # c2
    
    # c3 = 1 + tau / (b3 + 1e-36)
    movsd %xmm7, %xmm9
    addsd .LC_1e_36(%rip), %xmm9
    movsd %xmm8, %xmm12
    divsd %xmm9, %xmm12
    addsd .LC_one(%rip), %xmm12    # c3
    
    # Compute right face value
    # right = (2s0 - 7s1 + 11s2)/6 * w1 + (-s1 + 5s2 + 2s3)/6 * w2 + (2s2 + 5s3 - s4)/6 * w3
    movsd %xmm0, %xmm13
    mulsd .LC_two(%rip), %xmm13
    movsd %xmm1, %xmm14
    mulsd .LC_seven(%rip), %xmm14
    subsd %xmm14, %xmm13
    movsd %xmm2, %xmm14
    mulsd .LC_eleven(%rip), %xmm14
    addsd %xmm14, %xmm13
    divsd .LC_six(%rip), %xmm13    # (2s0 - 7s1 + 11s2)/6
    
    movsd %xmm1, %xmm14
    negsd %xmm14
    movsd %xmm2, %xmm15
    mulsd .LC_five(%rip), %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm9
    mulsd .LC_two(%rip), %xmm9
    addsd %xmm9, %xmm14
    divsd .LC_six(%rip), %xmm14    # (-s1 + 5s2 + 2s3)/6
    
    # For now, store intermediate values
    movsd %xmm13, -40(%rbp)
    movsd %xmm14, -48(%rbp)
    movsd %xmm10, -56(%rbp)  # c1
    movsd %xmm11, -64(%rbp)  # c2
    movsd %xmm12, -72(%rbp)  # c3
    
    inc %r8d
    jmp .var_loop
    
.var_loop_done:
    inc %rcx
    jmp .reconstruction_loop
    
.reconstruction_done:
    # Step 3: Riemann solver for each face
    mov $0, %rcx
    
.riemann_loop:
    cmp %r12, %rcx
    jg .riemann_done
    
    # For face rcx: left state from cell rcx-1, right state from cell rcx
    lea (%rcx, 2), %rax      # rcx - 1 + 3
    mov $7, %rdx
    imul %rdx, %rax
    
    # Load left state (cell rcx-1, reconstructed right face)
    movsd (%r13, %rax, 1), %xmm0     # density_L
    movsd 8(%r13, %rax, 1), %xmm1    # u_L
    movsd 16(%r13, %rax, 1), %xmm2   # v_L
    movsd 24(%r13, %rax, 1), %xmm3   # w_L
    movsd 32(%r13, %rax, 1), %xmm4   # p_L
    movsd 40(%r13, %rax, 1), %xmm5   # gamma_L
    movsd 48(%r13, %rax, 1), %xmm6   # e_L
    
    movsd %xmm0, -80(%rbp)
    movsd %xmm1, -88(%rbp)
    movsd %xmm2, -96(%rbp)
    movsd %xmm3, -104(%rbp)
    movsd %xmm4, -112(%rbp)
    movsd %xmm5, -120(%rbp)
    movsd %xmm6, -128(%rbp)
    
    # Load right state (cell rcx, reconstructed left face)
    lea (%rcx, 3), %rax
    mov $7, %rdx
    imul %rdx, %rax
    
    movsd (%r13, %rax, 1), %xmm0     # density_R
    movsd 8(%r13, %rax, 1), %xmm1    # u_R
    movsd 16(%r13, %rax, 1), %xmm2   # v_R
    movsd 24(%r13, %rax, 1), %xmm3   # w_R
    movsd 32(%r13, %rax, 1), %xmm4   # p_R
    movsd 40(%r13, %rax, 1), %xmm5   # gamma_R
    movsd 48(%r13, %rax, 1), %xmm6   # e_R
    
    movsd %xmm0, -136(%rbp)
    movsd %xmm1, -144(%rbp)
    movsd %xmm2, -152(%rbp)
    movsd %xmm3, -160(%rbp)
    movsd %xmm4, -168(%rbp)
    movsd %xmm5, -176(%rbp)
    movsd %xmm6, -184(%rbp)
    
    # Check if tiny condition
    movsd -8(%rbp), %xmm7
    minsd -80(%rbp), %xmm7
    minsd -136(%rbp), %xmm7
    minsd -112(%rbp), %xmm7
    minsd -168(%rbp), %xmm7
    
    comisd %xmm7, -8(%rbp)
    jbe .flux_zero
    
    # Compute sound speeds and wave speeds
    # SL = min(u_L - c_L, u_R - c_R)
    # SR = max(u_L + c_L, u_R + c_R)
    
    movsd -120(%rbp), %xmm0  # gamma_L
    mulsd -112(%rbp), %xmm0  # gamma_L * p_L
    movsd -80(%rbp), %xmm1   # density_L
    divsd %xmm1, %xmm0       # (gamma_L * p_L) / density_L
    sqrtsd %xmm0, %xmm0      # c_L
    
    movsd -176(%rbp), %xmm7  # gamma_R
    mulsd -168(%rbp), %xmm7  # gamma_R * p_R
    movsd -136(%rbp), %xmm8  # density_R
    divsd %xmm8, %xmm7       # (gamma_R * p_R) / density_R
    sqrtsd %xmm7, %xmm7      # c_R
    
    movsd -88(%rbp), %xmm1   # u_L
    movsd %xmm1, %xmm2
    subsd %xmm0, %xmm2       # u_L - c_L
    
    movsd -144(%rbp), %xmm3  # u_R
    movsd %xmm3, %xmm4
    subsd %xmm7, %xmm4       # u_R - c_R
    
    minsd %xmm4, %xmm2       # SL = min(u_L - c_L, u_R - c_R)
    movsd %xmm2, -192(%rbp)  # store SL
    
    movsd %xmm1, %xmm2
    addsd %xmm0, %xmm2       # u_L + c_L
    
    movsd %xmm3, %xmm4
    addsd %xmm7, %xmm4       # u_R + c_R
    
    maxsd %xmm4, %xmm2       # SR = max(u_L + c_L, u_R + c_R)
    movsd %xmm2, -200(%rbp)  # store SR
    
    # Compute conserved vectors
    # Left: (rho_L, rho_L * u_L, rho_L * v_L, rho_L * w_L, 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + e_L)
    movsd -80(%rbp), %xmm0   # rho_L
    
    movsd %xmm0, %xmm1
    mulsd -88(%rbp), %xmm1   # rho_L * u_L
    
    movsd %xmm0, %xmm2
    mulsd -96(%rbp), %xmm2   # rho_L * v_L
    
    movsd %xmm0, %xmm3
    mulsd -104(%rbp), %xmm3  # rho_L * w_L
    
    movsd -88(%rbp), %xmm4
    mulsd %xmm4, %xmm4       # u_L^2
    movsd -96(%rbp), %xmm5
    mulsd %xmm5, %xmm5       # v_L^2
    addsd %xmm5, %xmm4
    movsd -104(%rbp), %xmm5
    mulsd %xmm5, %xmm5       # w_L^2
    addsd %xmm5, %xmm4       # u_L^2 + v_L^2 + w_L^2
    mulsd .LC_half(%rip), %xmm4
    mulsd %xmm0, %xmm4
    addsd -128(%rbp), %xmm4  # 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + e_L
    
    movsd %xmm0, -208(%rbp)
    movsd %xmm1, -216(%rbp)
    movsd %xmm2, -224(%rbp)
    movsd %xmm3, -232(%rbp)
    movsd %xmm4, -240(%rbp)
    
    # Right: (rho_R, rho_R * u_R, rho_R * v_R, rho_R * w_R, 0.5*rho_R*(u_R^2+v_R^2+w_R^2) + e_R)
    movsd -136(%rbp), %xmm0  # rho_R
    
    movsd %xmm0, %xmm1
    mulsd -144(%rbp), %xmm1  # rho_R * u_R
    
    movsd %xmm0, %xmm2
    mulsd -152(%rbp), %xmm2  # rho_R * v_R
    
    movsd %xmm0, %xmm3
    mulsd -160(%rbp), %xmm3  # rho_R * w_R
    
    movsd -144(%rbp), %xmm4
    mulsd %xmm4, %xmm4       # u_R^2
    movsd -152(%rbp), %xmm5
    mulsd %xmm5, %xmm5       # v_R^2
    addsd %xmm5, %xmm4
    movsd -160(%rbp), %xmm5
    mulsd %xmm5, %xmm5       # w_R^2
    addsd %xmm5, %xmm4       # u_R^2 + v_R^2 + w_R^2
    mulsd .LC_half(%rip), %xmm4
    mulsd %xmm0, %xmm4
    addsd -184(%rbp), %xmm4  # 0.5*rho_R*(u_R^2+v_R^2+w_R^2) + e_R
    
    movsd %xmm0, -248(%rbp)
    movsd %xmm1, -256(%rbp)
    
    # For simplicity, use a basic flux computation (HLL-like)
    # This is a simplified version; the full implementation would need all the Riemann logic
    
    jmp .flux_computed
    
.flux_zero:
    # Set flux to zero for this face
    lea (%rcx, 5), %rax
    mov $5, %rdx
    imul %rdx, %rax
    movsd .LC_zero(%rip), %xmm0
    movsd %xmm0, (%rbx, %rax, 8)
    movsd %xmm0, 8(%rbx, %rax, 8)
    movsd %xmm0, 16(%rbx, %rax, 8)
    movsd %xmm0, 24(%rbx, %rax, 8)
    movsd %xmm0, 32(%rbx, %rax, 8)
    
    jmp .riemann_next
    
.flux_computed:
    # Placeholder for flux computation
    
.riemann_next:
    inc %rcx
    jmp .riemann_loop
    
.riemann_done:
    # Step 4: Viscosity
    cmp $0, -32(%rbp)        # check if cvisc != 0
    je .viscosity_done
    
    mov $0, %rcx
    
.viscosity_loop:
    cmp %r12, %rcx
    jge .viscosity_done
    
    # Add viscous flux
    
    inc %rcx
    jmp .viscosity_loop
    
.viscosity_done:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Constants
.section .data
.LC_zero:           .double 0.0
.LC_one:            .double 1.0
.LC_two:            .double 2.0
.LC_three:          .double 3.0
.LC_four:           .double 4.0
.LC_five:           .double 5.0
.LC_six:            .double 6.0
.LC_seven:          .double 7.0
.LC_eleven:         .double 11.0
.LC_half:           .double 0.5
.LC_13_12:          .double 1.083333333333333
.LC_1_4:            .double 0.25
.LC_1e_36:          .double 1e-36
.LC_1e_99:          .double 1e-99
.LC_0p85:           .double 0.85
.LC_0p75:           .double 0.75
.LC_0p10:           .double 0.10
.LC_0p50:           .double 0.50
.LC_abs_mask:       .quad 0x7fffffffffffffff
                    .quad 0x7fffffffffffffff
