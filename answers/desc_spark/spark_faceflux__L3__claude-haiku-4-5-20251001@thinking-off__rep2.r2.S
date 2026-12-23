.globl spark_faceflux

.section .rodata
.align 8

const_1e_99: .double 1e-99
const_1e_36: .double 1e-36
const_13_12: .double 1.08333333333333333333
const_1_4: .double 0.25
const_0p85: .double 0.85
const_0p75: .double 0.75
const_0p25: .double 0.25
const_0p1: .double 0.1
const_0p6: .double 0.6
const_0p3: .double 0.3
const_0p5: .double 0.5
const_2: .double 2.0
const_7: .double 7.0
const_11: .double 11.0
const_neg1: .double -1.0
const_5: .double 5.0
const_6: .double 6.0

.text

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
    # Arguments:
    # rdi = n
    # rsi = q pointer
    # rdx = shock pointer
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux pointer (passed on stack in System V AMD64 ABI)
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = q
    mov %rdx, %r14          # r14 = shock
    mov %rcx, %rbx          # rbx = hybrid
    
    # Get flux pointer from stack (System V ABI)
    mov 176(%rsp), %r15     # r15 = flux (at rbp+16 = rsp+128+48)
    
    # Save FP arguments
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    
    # ============================================================
    # Main loop over faces
    # ============================================================
    
    xor %r10, %r10          # r10 = f (face index, 0 to n)
    
.flux_loop:
    cmp %r12, %r10
    jg .flux_done
    
    # Face f is between cells f-1 and f
    mov %r10, %r11
    sub $1, %r11            # r11 = f-1 (left cell)
    mov %r10, %rax          # rax = f (right cell)
    
    # Calculate q array indices
    # q[7*(i+4)+v] for cell i
    
    # Left cell: f-1
    mov %r11, %rcx
    add $4, %rcx
    imul $7, %rcx           # rcx = 7*(f-1+4) = 7*(f+3)
    
    # Right cell: f
    mov %rax, %rdx
    add $4, %rdx
    imul $7, %rdx           # rdx = 7*(f+4)
    
    # Load left state (cell f-1)
    movsd 0(%r13, %rcx, 8), %xmm4    # rho_L = q[rcx+0]
    movsd 8(%r13, %rcx, 8), %xmm5    # u_L = q[rcx+1]
    movsd 16(%r13, %rcx, 8), %xmm6   # v_L = q[rcx+2]
    movsd 24(%r13, %rcx, 8), %xmm7   # w_L = q[rcx+3]
    movsd 32(%r13, %rcx, 8), %xmm8   # p_L = q[rcx+4]
    movsd 40(%r13, %rcx, 8), %xmm9   # gamma_L = q[rcx+5]
    movsd 48(%r13, %rcx, 8), %xmm10  # e_L = q[rcx+6]
    
    # Load right state (cell f)
    movsd 0(%r13, %rdx, 8), %xmm11   # rho_R = q[rdx+0]
    movsd 8(%r13, %rdx, 8), %xmm12   # u_R = q[rdx+1]
    movsd 16(%r13, %rdx, 8), %xmm13  # v_R = q[rdx+2]
    movsd 24(%r13, %rdx, 8), %xmm14  # w_R = q[rdx+3]
    movsd 32(%r13, %rdx, 8), %xmm15  # p_R = q[rdx+4]
    
    # Check for tiny densities/pressures
    movsd -8(%rbp), %xmm0   # tiny
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm4
    jbe .flux_is_zero
    comisd %xmm0, %xmm4
    jb .flux_is_zero
    comisd %xmm1, %xmm11
    jbe .flux_is_zero
    comisd %xmm0, %xmm11
    jb .flux_is_zero
    comisd %xmm1, %xmm8
    jbe .flux_is_zero
    comisd %xmm0, %xmm8
    jb .flux_is_zero
    comisd %xmm1, %xmm15
    jbe .flux_is_zero
    comisd %xmm0, %xmm15
    jb .flux_is_zero
    
    # Compute sound speeds
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd %xmm9, %xmm0
    mulsd %xmm8, %xmm0
    divsd %xmm4, %xmm0
    sqrtsd %xmm0, %xmm0     # c_L in xmm0
    
    # Save c_L
    movsd %xmm0, -40(%rbp)
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd 40(%r13, %rdx, 8), %xmm1  # gamma_R
    movsd %xmm1, %xmm2
    mulsd %xmm15, %xmm2
    divsd %xmm11, %xmm2
    sqrtsd %xmm2, %xmm2     # c_R in xmm2
    
    # Save c_R
    movsd %xmm2, -48(%rbp)
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd -40(%rbp), %xmm0
    movsd %xmm5, %xmm1
    subsd %xmm0, %xmm1      # u_L - c_L
    movsd -48(%rbp), %xmm0
    movsd %xmm12, %xmm2
    subsd %xmm0, %xmm2      # u_R - c_R
    comisd %xmm2, %xmm1
    jbe .sl_is_xmm1
    movsd %xmm2, %xmm1
.sl_is_xmm1:
    movsd %xmm1, -56(%rbp)  # Save SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd -40(%rbp), %xmm0
    movsd %xmm5, %xmm1
    addsd %xmm0, %xmm1      # u_L + c_L
    movsd -48(%rbp), %xmm0
    movsd %xmm12, %xmm2
    addsd %xmm0, %xmm2      # u_R + c_R
    comisd %xmm1, %xmm2
    jbe .sr_is_xmm1
    movsd %xmm2, %xmm1
.sr_is_xmm1:
    movsd %xmm1, -64(%rbp)  # Save SR
    
    # Determine which flux to use
    movsd -56(%rbp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .check_sr_flux
    
    # SL >= 0: use left physical flux
    jmp .compute_left_flux
    
.check_sr_flux:
    movsd -64(%rbp), %xmm0  # SR
    comisd %xmm1, %xmm0
    jge .compute_hll
    
    # SR < 0: use right physical flux
    jmp .compute_right_flux
    
.compute_hll:
    # HLL flux (simplified for now, use left)
    jmp .compute_left_flux
    
.compute_left_flux:
    # flux = (rho*u, rho*u*u+p, rho*u*v, rho*u*w, (E+p)*u)
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0      # rho_L * u_L
    movsd %xmm0, -72(%rbp)  # Save rho*u
    
    # E_L = 0.5 * rho * (u^2 + v^2 + w^2) + e
    movsd %xmm5, %xmm0
    mulsd %xmm5, %xmm0      # u^2
    movsd %xmm6, %xmm1
    mulsd %xmm6, %xmm1      # v^2
    addsd %xmm1, %xmm0
    movsd %xmm7, %xmm1
    mulsd %xmm7, %xmm1      # w^2
    addsd %xmm1, %xmm0      # u^2 + v^2 + w^2
    movsd const_0p5(%rip), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm4, %xmm0
    addsd %xmm10, %xmm0     # E_L
    movsd %xmm0, -80(%rbp)  # Save E_L
    
    # Mark as left flux
    mov $0, -88(%rbp)
    jmp .store_flux_components
    
.compute_right_flux:
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0     # rho_R * u_R
    movsd %xmm0, -72(%rbp)  # Save rho*u
    
    # E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + e_R
    movsd %xmm12, %xmm0
    mulsd %xmm12, %xmm0     # u^2
    movsd %xmm13, %xmm1
    mulsd %xmm13, %xmm1     # v^2
    addsd %xmm1, %xmm0
    movsd %xmm14, %xmm1
    mulsd %xmm14, %xmm1     # w^2
    addsd %xmm1, %xmm0      # u^2 + v^2 + w^2
    movsd const_0p5(%rip), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm11, %xmm0
    movsd 48(%r13, %rdx, 8), %xmm1  # e_R
    addsd %xmm1, %xmm0     # E_R
    movsd %xmm0, -80(%rbp)  # Save E_R
    
    # Mark as right flux
    mov $1, -88(%rbp)
    
.store_flux_components:
    mov %r10, %rax
    imul $5, %rax
    
    movsd -72(%rbp), %xmm0  # rho * u
    
    # flux[5*f + 0] = rho * u (mass)
    movsd %xmm0, 0(%r15, %rax, 8)
    
    # flux[5*f + 1] = rho * u * u + p (x-momentum)
    # Need to check which side we're using
    mov -88(%rbp), %rcx
    test %rcx, %rcx
    jz .left_momentum
    
    # Right side
    movsd %xmm0, %xmm1
    mulsd %xmm12, %xmm1     # rho*u * u_R
    addsd %xmm15, %xmm1     # + p_R
    movsd %xmm1, 8(%r15, %rax, 8)
    
    # flux[5*f + 2] = rho * u * v (y-momentum)
    movsd %xmm0, %xmm1
    mulsd %xmm13, %xmm1
    movsd %xmm1, 16(%r15, %rax, 8)
    
    # flux[5*f + 3] = rho * u * w (z-momentum)
    movsd %xmm0, %xmm1
    mulsd %xmm14, %xmm1
    movsd %xmm1, 24(%r15, %rax, 8)
    
    # flux[5*f + 4] = (E + p) * u (energy)
    movsd -80(%rbp), %xmm1  # E
    addsd %xmm15, %xmm1     # E + p_R
    mulsd %xmm12, %xmm1     # * u_R
    movsd %xmm1, 32(%r15, %rax, 8)
    
    jmp .add_viscosity
    
.left_momentum:
    # Left side
    movsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1      # rho*u * u_L
    addsd %xmm8, %xmm1      # + p_L
    movsd %xmm1, 8(%r15, %rax, 8)
    
    # flux[5*f + 2] = rho * u * v (y-momentum)
    movsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm1, 16(%r15, %rax, 8)
    
    # flux[5*f + 3] = rho * u * w (z-momentum)
    movsd %xmm0, %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm1, 24(%r15, %rax, 8)
    
    # flux[5*f + 4] = (E + p) * u (energy)
    movsd -80(%rbp), %xmm1  # E
    addsd %xmm8, %xmm1      # E + p_L
    mulsd %xmm5, %xmm1      # * u_L
    movsd %xmm1, 32(%r15, %rax, 8)
    
    jmp .add_viscosity
    
.flux_is_zero:
    # Set flux to zero
    mov %r10, %rax
    imul $5, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r15, %rax, 8)
    movsd %xmm0, 8(%r15, %rax, 8)
    movsd %xmm0, 16(%r15, %rax, 8)
    movsd %xmm0, 24(%r15, %rax, 8)
    movsd %xmm0, 32(%r15, %rax, 8)
    
.add_viscosity:
    # Add viscosity term: nu = cvisc * max(u_A - u_B, 0)
    movsd -32(%rbp), %xmm0  # cvisc
    xorpd %xmm1, %xmm1
    
    movsd %xmm5, %xmm2
    subsd %xmm12, %xmm2     # u_A - u_B
    comisd %xmm1, %xmm2
    jb .no_viscosity
    
    mulsd %xmm0, %xmm2      # nu
    
    # Add viscosity to flux
    # Add nu * (conserved_A - conserved_B)
    mov %r10, %rax
    imul $5, %rax
    
    # conserved_A: (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    # conserved_B: (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)
    
    movsd %xmm4, %xmm0
    subsd %xmm11, %xmm0
    mulsd %xmm2, %xmm0
    addsd 0(%r15, %rax, 8), %xmm0
    movsd %xmm0, 0(%r15, %rax, 8)
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm12, %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd 8(%r15, %rax, 8), %xmm0
    movsd %xmm0, 8(%r15, %rax, 8)
    
    movsd %xmm4, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm13, %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd 16(%r15, %rax, 8), %xmm0
    movsd %xmm0, 16(%r15, %rax, 8)
    
    movsd %xmm4, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm14, %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd 24(%r15, %rax, 8), %xmm0
    movsd %xmm0, 24(%r15, %rax, 8)
    
    # For energy: E_L - E_R
    movsd -80(%rbp), %xmm0  # This is E from flux calc
    
    # Recompute E values
    movsd %xmm5, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm6, %xmm3
    mulsd %xmm6, %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm7, %xmm3
    mulsd %xmm7, %xmm3
    addsd %xmm3, %xmm1
    movsd const_0p5(%rip), %xmm3
    mulsd %xmm3, %xmm1
    mulsd %xmm4, %xmm1
    addsd %xmm10, %xmm1     # E_L
    
    movsd %xmm12, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm13, %xmm3
    mulsd %xmm13, %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm14, %xmm3
    mulsd %xmm14, %xmm3
    addsd %xmm3, %xmm0
    movsd const_0p5(%rip), %xmm3
    mulsd %xmm3, %xmm0
    mulsd %xmm11, %xmm0
    movsd 48(%r13, %rdx, 8), %xmm3
    addsd %xmm3, %xmm0     # E_R
    
    subsd %xmm0, %xmm1     # E_L - E_R
    mulsd %xmm2, %xmm1
    addsd 32(%r15, %rax, 8), %xmm1
    movsd %xmm1, 32(%r15, %rax, 8)
    
.no_viscosity:
    
    inc %r10
    jmp .flux_loop
    
.flux_done:
    
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
