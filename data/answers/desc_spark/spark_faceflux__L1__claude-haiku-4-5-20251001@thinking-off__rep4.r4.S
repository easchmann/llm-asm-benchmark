.section .rodata
.align 8
const_0p1: .double 0.1
const_0p25: .double 0.25
const_0p3: .double 0.3
const_0p5: .double 0.5
const_0p6: .double 0.6
const_0p75: .double 0.75
const_0p85: .double 0.85
const_1: .double 1.0
const_2: .double 2.0
const_3: .double 3.0
const_4: .double 4.0
const_5: .double 5.0
const_6: .double 6.0
const_7: .double 7.0
const_11: .double 11.0
const_13_12: .double 1.083333333333333
const_1_4: .double 0.25
const_1e_36: .double 1e-36
const_1e_99: .double 1e-99
d_right: .double 0.1, 0.6, 0.3
d_left: .double 0.3, 0.6, 0.1

.text
.globl spark_faceflux
.align 16

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $1024, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments
    mov %rdi, %r15           # n
    mov %rsi, %r11           # q
    mov %rdx, %r10           # shock
    mov %rcx, %r9            # hybrid
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    mov %r8, -40(%rbp)       # flux
    
    # Allocate flat array: (n+2) doubles
    mov %r15, %rax
    add $2, %rax
    imul $8, %rax
    sub %rax, %rsp
    mov %rsp, %r12           # flat array
    
    # Allocate left array: (n+2)*56 bytes
    mov %r15, %rax
    add $2, %rax
    imul $56, %rax
    sub %rax, %rsp
    and $-32, %rsp
    mov %rsp, %r13           # left array
    
    # Allocate right array: (n+2)*56 bytes
    mov %r15, %rax
    add $2, %rax
    imul $56, %rax
    sub %rax, %rsp
    and $-32, %rsp
    mov %rsp, %r14           # right array
    
    # ===== STEP 1: Compute flattening coefficients =====
    mov $-1, %rbx
    
.L_flatten_loop:
    cmp %r15, %rbx
    jg .L_flatten_done
    
    movsd const_1(%rip), %xmm4
    mov $-1, %r8
    
.L_flatten_j_loop:
    cmp $1, %r8
    jg .L_flatten_j_done
    
    # j = rbx + r8
    mov %rbx, %rax
    add %r8, %rax
    
    # Access q[7*(j+4)+v]: cell at index j, variable v
    mov %rax, %rcx
    add $4, %rcx
    imul $56, %rcx
    
    # p[j-1] at offset 32 (variable 4)
    mov %rcx, %rdx
    sub $56, %rdx
    movsd 32(%r11,%rdx), %xmm5
    
    # p[j] 
    movsd 32(%r11,%rcx), %xmm6
    movsd 8(%r11,%rcx), %xmm7      # u[j]
    movsd 40(%r11,%rcx), %xmm14    # gamma[j]
    
    # p[j+1]
    mov %rcx, %rdx
    add $56, %rdx
    movsd 32(%r11,%rdx), %xmm8
    
    # p[j-2]
    mov %rcx, %rdx
    sub $112, %rdx
    movsd 32(%r11,%rdx), %xmm9
    
    # p[j+2]
    mov %rcx, %rdx
    add $112, %rdx
    movsd 32(%r11,%rdx), %xmm10
    
    # d1 = |p[j+1] - p[j-1]|
    movsd %xmm8, %xmm11
    subsd %xmm5, %xmm11
    call .L_abs_double
    movsd %xmm11, %xmm15
    
    # d2 = |p[j+2] - p[j-2]|
    movsd %xmm10, %xmm11
    subsd %xmm9, %xmm11
    call .L_abs_double
    
    # beta = d1 / max(d2, 1e-99)
    movsd const_1e_99(%rip), %xmm12
    maxsd %xmm11, %xmm12
    movsd %xmm15, %xmm13
    divsd %xmm12, %xmm13
    
    # z = d1 / (gamma[j] * p[j])
    movsd %xmm14, %xmm11
    mulsd %xmm6, %xmm11
    movsd %xmm15, %xmm12
    divsd %xmm11, %xmm12
    
    # g_beta = max(0, min(1, (0.85 - beta) / 0.1))
    movsd const_0p85(%rip), %xmm11
    subsd %xmm13, %xmm11
    movsd const_0p1(%rip), %xmm13
    divsd %xmm13, %xmm11
    xorpd %xmm13, %xmm13
    maxsd %xmm13, %xmm11
    movsd const_1(%rip), %xmm13
    minsd %xmm13, %xmm11
    
    # Check if u[j+1] < u[j-1]
    mov %rcx, %rdx
    add $56, %rdx
    movsd 8(%r11,%rdx), %xmm13
    
    mov %rcx, %rdx
    sub $56, %rdx
    movsd 8(%r11,%rdx), %xmm9
    
    comisd %xmm9, %xmm13
    jae .L_flatten_u_ge
    
    # u[j+1] < u[j-1]
    movsd const_0p75(%rip), %xmm13
    subsd %xmm12, %xmm13
    movsd const_0p5(%rip), %xmm9
    divsd %xmm9, %xmm13
    xorpd %xmm9, %xmm9
    maxsd %xmm9, %xmm13
    movsd const_1(%rip), %xmm9
    minsd %xmm9, %xmm13
    maxsd %xmm13, %xmm11
    jmp .L_flatten_u_done
    
.L_flatten_u_ge:
    movsd const_1(%rip), %xmm11
    
.L_flatten_u_done:
    minsd %xmm11, %xmm4
    add $1, %r8
    jmp .L_flatten_j_loop
    
.L_flatten_j_done:
    mov %rbx, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm4, (%r12,%rax)
    add $1, %rbx
    jmp .L_flatten_loop
    
.L_flatten_done:
    
    # ===== STEP 2: Compute face states =====
    mov $-1, %rbx
    
.L_face_c_loop:
    cmp %r15, %rbx
    jg .L_face_done
    
    mov $0, %r8
    
.L_face_k_loop:
    cmp $7, %r8
    jge .L_face_c_next
    
    # Get s0..s4 for variable k
    mov %rbx, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    mov %r8, %rcx
    imul $8, %rcx
    add %rcx, %rax
    movsd (%r11,%rax), %xmm0
    
    mov %rbx, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    mov %r8, %rcx
    imul $8, %rcx
    add %rcx, %rax
    movsd (%r11,%rax), %xmm1
    
    mov %rbx, %rax
    add $4, %rax
    imul $56, %rax
    mov %r8, %rcx
    imul $8, %rcx
    add %rcx, %rax
    movsd (%r11,%rax), %xmm2
    
    mov %rbx, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    mov %r8, %rcx
    imul $8, %rcx
    add %rcx, %rax
    movsd (%r11,%rax), %xmm3
    
    mov %rbx, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    mov %r8, %rcx
    imul $8, %rcx
    add %rcx, %rax
    movsd (%r11,%rax), %xmm4
    
    # Compute smoothness indicators
    call .L_compute_smoothness
    
    movsd %xmm5, -48(%rbp)
    movsd %xmm6, -56(%rbp)
    movsd %xmm7, -64(%rbp)
    
    # tau = |b1 - b3|
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    call .L_abs_double
    
    # Compute weights and interpolations
    call .L_compute_weights_and_interp
    
    # Apply flattening
    mov %rbx, %rax
    add $1, %rax
    imul $8, %rax
    movsd (%r12,%rax), %xmm5
    
    movsd -96(%rbp), %xmm6
    movsd -104(%rbp), %xmm7
    
    # Reload s2
    mov %rbx, %rax
    add $4, %rax
    imul $56, %rax
    mov %r8, %rcx
    imul $8, %rcx
    add %rcx, %rax
    movsd (%r11,%rax), %xmm14
    
    movsd const_1(%rip), %xmm9
    subsd %xmm5, %xmm9
    
    movsd %xmm6, %xmm10
    subsd %xmm14, %xmm10
    mulsd %xmm5, %xmm10
    movsd %xmm14, %xmm11
    mulsd %xmm9, %xmm11
    addsd %xmm11, %xmm10
    
    movsd %xmm14, %xmm11
    subsd %xmm7, %xmm11
    mulsd %xmm5, %xmm11
    movsd %xmm14, %xmm12
    mulsd %xmm9, %xmm12
    addsd %xmm12, %xmm11
    
    # Monotonicity check
    movsd %xmm10, %xmm12
    subsd %xmm14, %xmm12
    movsd %xmm14, %xmm13
    subsd %xmm11, %xmm13
    mulsd %xmm13, %xmm12
    xorpd %xmm13, %xmm13
    comisd %xmm13, %xmm12
    ja .L_face_mono_ok
    movsd %xmm14, %xmm10
    movsd %xmm14, %xmm11
    
.L_face_mono_ok:
    # Store in right and left
    mov %rbx, %rax
    add $1, %rax
    imul $56, %rax
    mov %r8, %rcx
    imul $8, %rcx
    add %rcx, %rax
    movsd %xmm10, (%r14,%rax)
    movsd %xmm11, (%r13,%rax)
    
    add $1, %r8
    jmp .L_face_k_loop
    
.L_face_c_next:
    # Enforce minimums
    mov %rbx, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd -16(%rbp), %xmm5
    movsd (%r14,%rax), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%r14,%rax)
    movsd (%r13,%rax), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%r13,%rax)
    
    movsd -24(%rbp), %xmm5
    mov %rax, %rcx
    add $32, %rcx
    movsd (%r14,%rcx), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%r14,%rcx)
    movsd (%r13,%rcx), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%r13,%rcx)
    
    add $1, %rbx
    jmp .L_face_c_loop
    
.L_face_done:
    
    # ===== STEP 3 & 4: Riemann and viscosity =====
    xor %rbx, %rbx
    
.L_flux_loop:
    cmp %r15, %rbx
    jge .L_flux_done
    
    # Get right[f-1] (L state)
    mov %rbx, %rax
    sub $1, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd (%r14,%rax), %xmm0     # rho_L
    movsd 8(%r14,%rax), %xmm1    # u_L
    movsd 16(%r14,%rax), %xmm2   # v_L
    movsd 24(%r14,%rax), %xmm3   # w_L
    movsd 32(%r14,%rax), %xmm4   # p_L
    movsd 40(%r14,%rax), %xmm5   # gamma_L
    movsd 48(%r14,%rax), %xmm6   # re_L
    
    # Get left[f] (R state)
    mov %rbx, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm7     # rho_R
    movsd 8(%r13,%rax), %xmm8    # u_R
    movsd 16(%r13,%rax), %xmm9   # v_R
    movsd 24(%r13,%rax), %xmm10  # w_R
    movsd 32(%r13,%rax), %xmm11  # p_R
    movsd 40(%r13,%rax), %xmm12  # gamma_R
    movsd 48(%r13,%rax), %xmm13  # re_R
    
    # Store states for later use
    movsd %xmm0, -48(%rbp)
    movsd %xmm1, -56(%rbp)
    movsd %xmm2, -64(%rbp)
    movsd %xmm3, -72(%rbp)
    movsd %xmm4, -80(%rbp)
    movsd %xmm5, -88(%rbp)
    movsd %xmm6, -96(%rbp)
    movsd %xmm7, -104(%rbp)
    movsd %xmm8, -112(%rbp)
    movsd %xmm9, -120(%rbp)
    movsd %xmm10, -128(%rbp)
    movsd %xmm11, -136(%rbp)
    movsd %xmm12, -144(%rbp)
    movsd %xmm13, -152(%rbp)
    
    # Check for tiny values
    movsd -8(%rbp), %xmm14
    call .L_check_tiny
    # If tiny detected, result is zero flux
    cmp $1, %rax
    je .L_flux_zero
    
    # Compute wavespeeds
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd -88(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -48(%rbp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -160(%rbp)   # c_L
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd -144(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -104(%rbp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -168(%rbp)   # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd -56(%rbp), %xmm0
    subsd -160(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    subsd -168(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -176(%rbp)   # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd -56(%rbp), %xmm0
    addsd -160(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    addsd -168(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -184(%rbp)   # SR
    
    # Compute conservative variables
    # E_L = 0.5*rho_L*(u_L^2 + v_L^2 + w_L^2) + re_L
    movsd -56(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -64(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -72(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -48(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd const_0p5(%rip), %xmm0
    addsd -96(%rbp), %xmm0
    movsd %xmm0, -192(%rbp)   # E_L
    
    # E_R
    movsd -112(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -120(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -104(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd const_0p5(%rip), %xmm0
    addsd -152(%rbp), %xmm0
    movsd %xmm0, -200(%rbp)   # E_R
    
    # Flux_L[0] = rho_L * u_L
    movsd -48(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0
    movsd %xmm0, -208(%rbp)
    
    # Flux_L[1] = rho_L * u_L^2 + p_L
    movsd -56(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -48(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    addsd -80(%rbp), %xmm0
    movsd %xmm0, -216(%rbp)
    
    # Flux_L[2] = rho_L * u_L * v_L
    movsd -48(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0
    mulsd -64(%rbp), %xmm0
    movsd %xmm0, -224(%rbp)
    
    # Flux_L[3] = rho_L * u_L * w_L
    movsd -48(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0
    mulsd -72(%rbp), %xmm0
    movsd %xmm0, -232(%rbp)
    
    # Flux_L[4] = (E_L + p_L) * u_L
    movsd -192(%rbp), %xmm0
    addsd -80(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0
    movsd %xmm0, -240(%rbp)
    
    # Similar for Flux_R
    # Flux_R[0] = rho_R * u_R
    movsd -104(%rbp), %xmm0
    mulsd -112(%rbp), %xmm0
    movsd %xmm0, -248(%rbp)
    
    # Flux_R[1] = rho_R * u_R^2 + p_R
    movsd -112(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -104(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    addsd -136(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)
    
    # Flux_R[2] = rho_R * u_R * v_R
    movsd -104(%rbp), %xmm0
    mulsd -112(%rbp), %xmm0
    mulsd -120(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)
    
    # Flux_R[3] = rho_R * u_R * w_R
    movsd -104(%rbp), %xmm0
    mulsd -112(%rbp), %xmm0
    mulsd -128(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)
    
    # Flux_R[4] = (E_R + p_R) * u_R
    movsd -200(%rbp), %xmm0
    addsd -136(%rbp), %xmm0
    mulsd -112(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)
    
    # Riemann solver
    movsd -176(%rbp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .L_flux_sl_positive
    
    # SL < 0, check SR
    movsd -184(%rbp), %xmm0  # SR
    comisd %xmm1, %xmm0
    jle .L_flux_sr_negative
    
    # SL < 0 < SR - use HLLC
    call .L_riemann_hllc
    jmp .L_flux_add_viscosity
    
.L_flux_sl_positive:
    # SL >= 0, use F_L
    movsd -208(%rbp), %xmm0
    movsd %xmm0, -288(%rbp)
    movsd -216(%rbp), %xmm0
    movsd %xmm0, -296(%rbp)
    movsd -224(%rbp), %xmm0
    movsd %xmm0, -304(%rbp)
    movsd -232(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    movsd -240(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    jmp .L_flux_add_viscosity
    
.L_flux_sr_negative:
    # SR < 0, use F_R
    movsd -248(%rbp), %xmm0
    movsd %xmm0, -288(%rbp)
    movsd -256(%rbp), %xmm0
    movsd %xmm0, -296(%rbp)
    movsd -264(%rbp), %xmm0
    movsd %xmm0, -304(%rbp)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    jmp .L_flux_add_viscosity
    
.L_flux_zero:
    # Zero flux
    xorpd %xmm0, %xmm0
    movsd %xmm0, -288(%rbp)
    movsd %xmm0, -296(%rbp)
    movsd %xmm0, -304(%rbp)
    movsd %xmm0, -312(%rbp)
    movsd %xmm0, -320(%rbp)
    
.L_flux_add_viscosity:
    # Get cells for artificial viscosity
    mov %rbx, %rcx
    sub $1, %rcx
    add $4, %rcx
    imul $56, %rcx
    
    movsd 8(%r11,%rcx), %xmm0  # u_A
    
    mov %rbx, %rcx
    add $4, %rcx
    imul $56, %rcx
    
    movsd 8(%r11,%rcx), %xmm1  # u_B
    
    subsd %xmm0, %xmm1
    call .L_max_neg
    # xmm1 now has nu
    
    movsd -32(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -328(%rbp)  # nu
    
    # Compute C_A
    mov %rbx, %rcx
    sub $1, %rcx
    add $4, %rcx
    imul $56, %rcx
    
    movsd (%r11,%rcx), %xmm0     # rho_A
    movsd 8(%r11,%rcx), %xmm1    # u_A
    movsd 16(%r11,%rcx), %xmm2   # v_A
    movsd 24(%r11,%rcx), %xmm3   # w_A
    movsd 48(%r11,%rcx), %xmm4   # re_A
    
    movsd %xmm0, -336(%rbp)
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, -344(%rbp)
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, -352(%rbp)
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, -360(%rbp)
    
    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    mulsd const_0p5(%rip), %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, -368(%rbp)
    
    # Compute C_B
    mov %rbx, %rcx
    add $4, %rcx
    imul $56, %rcx
    
    movsd (%r11,%rcx), %xmm0     # rho_B
    movsd 8(%r11,%rcx), %xmm1    # u_B
    movsd 16(%r11,%rcx), %xmm2   # v_B
    movsd 24(%r11,%rcx), %xmm3   # w_B
    movsd 48(%r11,%rcx), %xmm4   # re_B
    
    movsd %xmm0, -376(%rbp)
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, -384(%rbp)
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, -392(%rbp)
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, -400(%rbp)
    
    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    mulsd const_0p5(%rip), %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, -408(%rbp)
    
    # Add viscous flux
    mov -40(%rbp), %rsi
    mov %rbx, %rax
    imul $40, %rax
    
    movsd -328(%rbp), %xmm8  # nu
    
    movsd -288(%rbp), %xmm0
    movsd -336(%rbp), %xmm1
    movsd -376(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rax)
    
    add $8, %rax
    movsd -296(%rbp), %xmm0
    movsd -344(%rbp), %xmm1
    movsd -384(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rax)
    
    add $8, %rax
    movsd -304(%rbp), %xmm0
    movsd -352(%rbp), %xmm1
    movsd -392(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rax)
    
    add $8, %rax
    movsd -312(%rbp), %xmm0
    movsd -360(%rbp), %xmm1
    movsd -400(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rax)
    
    add $8, %rax
    movsd -320(%rbp), %xmm0
    movsd -368(%rbp), %xmm1
    movsd -408(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rax)
    
    add $1, %rbx
    jmp .L_flux_loop
    
.L_flux_done:
    
    mov %r14, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Compute smoothness indicators
# Input: xmm0=s0, xmm1=s1, xmm2=s2, xmm3=s3, xmm4=s4
# Output: xmm5=b1, xmm6=b2, xmm7=b3
.L_compute_smoothness:
    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    movsd const_13_12(%rip), %xmm8
    mulsd %xmm8, %xmm5
    
    movsd %xmm0, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    mulsd %xmm8, %xmm8
    movsd const_1_4(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm5
    
    # b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movsd %xmm1, %xmm6
    subsd %xmm2, %xmm6
    subsd %xmm2, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    movsd const_13_12(%rip), %xmm8
    mulsd %xmm8, %xmm6
    
    movsd %xmm1, %xmm8
    subsd %xmm3, %xmm8
    mulsd %xmm8, %xmm8
    movsd const_1_4(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm6
    
    # b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    movsd %xmm2, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    movsd const_13_12(%rip), %xmm8
    mulsd %xmm8, %xmm7
    
    movsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    movsd const_1_4(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    
    ret

# Compute weights and interpolations
.L_compute_weights_and_interp:
    push %rax
    
    movsd -48(%rbp), %xmm5
    movsd -56(%rbp), %xmm6
    movsd -64(%rbp), %xmm7
    
    movsd const_1e_36(%rip), %xmm9
    
    # c1 = 1 + tau / (b1 + 1e-36)
    movsd %xmm5, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    movsd const_1(%rip), %xmm10
    addsd %xmm11, %xmm10
    movsd %xmm10, -72(%rbp)
    
    # c2 = 1 + tau / (b2 + 1e-36)
    movsd %xmm6, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    movsd const_1(%rip), %xmm10
    addsd %xmm11, %xmm10
    movsd %xmm10, -80(%rbp)
    
    # c3 = 1 + tau / (b3 + 1e-36)
    movsd %xmm7, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    movsd const_1(%rip), %xmm10
    addsd %xmm11, %xmm10
    movsd %xmm10, -88(%rbp)
    
    # Right: d = (0.1, 0.6, 0.3)
    movsd const_0p1(%rip), %xmm10
    mulsd -72(%rbp), %xmm10
    movsd %xmm10, -112(%rbp)
    
    movsd const_0p6(%rip), %xmm10
    mulsd -80(%rbp), %xmm10
    movsd %xmm10, -120(%rbp)
    
    movsd const_0p3(%rip), %xmm10
    mulsd -88(%rbp), %xmm10
    movsd %xmm10, -128(%rbp)
    
    movsd -112(%rbp), %xmm10
    addsd -120(%rbp), %xmm10
    addsd -128(%rbp), %xmm10
    
    # r computation
    movsd -112(%rbp), %xmm11
    divsd %xmm10, %xmm11
    movsd %xmm0, %xmm13
    addsd %xmm0, %xmm13
    subsd %xmm1, %xmm13
    subsd %xmm1, %xmm13
    subsd %xmm1, %xmm13
    subsd %xmm1, %xmm13
    subsd %xmm1, %xmm13
    subsd %xmm1, %xmm13
    subsd %xmm1, %xmm13
    addsd %xmm2, %xmm13
    addsd %xmm2, %xmm13
    addsd %xmm2, %xmm13
    addsd %xmm2, %xmm13
    addsd %xmm2, %xmm13
    addsd %xmm2, %xmm13
    addsd %xmm2, %xmm13
    addsd %xmm2, %xmm13
    addsd %xmm2, %xmm13
    addsd %xmm2, %xmm13
    addsd %xmm2, %xmm13
    mulsd const_1(%rip), %xmm13
    divsd const_6(%rip), %xmm13
    mulsd %xmm11, %xmm13
    
    movsd -120(%rbp), %xmm11
    divsd %xmm10, %xmm11
    movsd %xmm1, %xmm14
    subsd %xmm1, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm3, %xmm14
    addsd %xmm3, %xmm14
    mulsd const_1(%rip), %xmm14
    divsd const_6(%rip), %xmm14
    mulsd %xmm11, %xmm14
    addsd %xmm14, %xmm13
    
    movsd -128(%rbp), %xmm11
    divsd %xmm10, %xmm11
    movsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm3, %xmm14
    addsd %xmm3, %xmm14
    addsd %xmm3, %xmm14
    addsd %xmm3, %xmm14
    addsd %xmm3, %xmm14
    subsd %xmm4, %xmm14
    mulsd const_1(%rip), %xmm14
    divsd const_6(%rip), %xmm14
    mulsd %xmm11, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm13, -96(%rbp)
    
    # Left: d = (0.3, 0.6, 0.1)
    movsd const_0p3(%rip), %xmm10
    mulsd -72(%rbp), %xmm10
    movsd %xmm10, -112(%rbp)
    
    movsd const_0p6(%rip), %xmm10
    mulsd -80(%rbp), %xmm10
    movsd %xmm10, -120(%rbp)
    
    movsd const_0p1(%rip), %xmm10
    mulsd -88(%rbp), %xmm10
    movsd %xmm10, -128(%rbp)
    
    movsd -112(%rbp), %xmm10
    addsd -120(%rbp), %xmm10
    addsd -128(%rbp), %xmm10
    
    # l computation
    movsd -112(%rbp), %xmm11
    divsd %xmm10, %xmm11
    movsd %xmm0, %xmm13
    subsd %xmm0, %xmm13
    addsd %xmm1, %xmm13
    addsd %xmm1, %xmm13
    addsd %xmm1, %xmm13
    addsd %xmm1, %xmm13
    addsd %xmm1, %xmm13
    addsd %xmm2, %xmm13
    addsd %xmm2, %xmm13
    mulsd const_1(%rip), %xmm13
    divsd const_6(%rip), %xmm13
    mulsd %xmm11, %xmm13
    
    movsd -120(%rbp), %xmm11
    divsd %xmm10, %xmm11
    movsd %xmm1, %xmm14
    addsd %xmm1, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    subsd %xmm3, %xmm14
    mulsd const_1(%rip), %xmm14
    divsd const_6(%rip), %xmm14
    mulsd %xmm11, %xmm14
    addsd %xmm14, %xmm13
    
    movsd -128(%rbp), %xmm11
    divsd %xmm10, %xmm11
    movsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    subsd %xmm3, %xmm14
    subsd %xmm3, %xmm14
    subsd %xmm3, %xmm14
    subsd %xmm3, %xmm14
    subsd %xmm3, %xmm14
    subsd %xmm3, %xmm14
    subsd %xmm3, %xmm14
    addsd %xmm4, %xmm14
    addsd %xmm4, %xmm14
    mulsd const_1(%rip), %xmm14
    divsd const_6(%rip), %xmm14
    mulsd %xmm11, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm13, -104(%rbp)
    
    pop %rax
    ret

# Check for tiny values
# Output: rax = 1 if tiny detected
.L_check_tiny:
    xor %rax, %rax
    
    movsd -48(%rbp), %xmm15
    xorpd %xmm8, %xmm8
    comisd %xmm8, %xmm15
    jbe .L_tiny_detected
    comisd %xmm14, %xmm15
    jb .L_tiny_detected
    
    movsd -104(%rbp), %xmm15
    comisd %xmm8, %xmm15
    jbe .L_tiny_detected
    comisd %xmm14, %xmm15
    jb .L_tiny_detected
    
    movsd -80(%rbp), %xmm15
    comisd %xmm8, %xmm15
    jbe .L_tiny_detected
    comisd %xmm14, %xmm15
    jb .L_tiny_detected
    
    movsd -136(%rbp), %xmm15
    comisd %xmm8, %xmm15
    jbe .L_tiny_detected
    comisd %xmm14, %xmm15
    jb .L_tiny_detected
    
    ret
    
.L_tiny_detected:
    mov $1, %rax
    ret

# HLLC Riemann solver
.L_riemann_hllc:
    # qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R) / (rho_R*(SR - u_R) - rho_L*(SL - u_L))
    
    movsd -104(%rbp), %xmm0  # rho_R
    movsd -112(%rbp), %xmm1  # u_R
    movsd -184(%rbp), %xmm2  # SR
    subsd %xmm1, %xmm2
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    
    movsd -48(%rbp), %xmm5   # rho_L
    movsd -56(%rbp), %xmm6   # u_L
    movsd -176(%rbp), %xmm7  # SL
    subsd %xmm6, %xmm7
    movsd %xmm5, %xmm8
    mulsd %xmm6, %xmm8
    movsd %xmm7, %xmm9
    mulsd %xmm8, %xmm9
    
    subsd %xmm9, %xmm4
    addsd -80(%rbp), %xmm4
    subsd -136(%rbp), %xmm4
    
    movsd -104(%rbp), %xmm0
    movsd -184(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -48(%rbp), %xmm1
    movsd -176(%rbp), %xmm2
    movsd -56(%rbp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    
    subsd %xmm1, %xmm0
    divsd %xmm0, %xmm4
    movsd %xmm4, -328(%rbp)  # qs
    
    # ps = rho_L*(SL - u_L)*(qs - u_L) + p_L
    movsd -48(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -328(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    addsd -80(%rbp), %xmm0
    movsd %xmm0, -336(%rbp)  # ps
    
    # Determine which side to use
    movsd -328(%rbp), %xmm0  # qs
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jl .L_hllc_right_side
    
    # qs >= 0: use left side
    movsd -176(%rbp), %xmm1  # SL
    movsd -56(%rbp), %xmm2   # u_L
    jmp .L_hllc_compute_star
    
.L_hllc_right_side:
    # qs < 0: check SR
    movsd -184(%rbp), %xmm0  # SR
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .L_hllc_right_compute
    
    # SR < 0, use F_R
    movsd -248(%rbp), %xmm0
    movsd %xmm0, -288(%rbp)
    movsd -256(%rbp), %xmm0
    movsd %xmm0, -296(%rbp)
    movsd -264(%rbp), %xmm0
    movsd %xmm0, -304(%rbp)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    ret
    
.L_hllc_right_compute:
    movsd -184(%rbp), %xmm1  # SR
    movsd -112(%rbp), %xmm2  # u_R
    
.L_hllc_compute_star:
    movsd %xmm1, -344(%rbp)  # S
    
    # d = S - qs
    subsd -328(%rbp), %xmm1
    movsd %xmm1, -352(%rbp)  # d
    
    # Compute Us and F
    # Us_0 = rho * (S - u) / d
    comisd %xmm2, -56(%rbp)  # u_L vs u_K
    je .L_hllc_use_left
    
    # Use left
    movsd -48(%rbp), %xmm0   # rho_L
    movsd -344(%rbp), %xmm1  # S
    movsd -56(%rbp), %xmm2   # u_L
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd -352(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -360(%rbp)  # Us_0
    
    jmp .L_hllc_us_computed
    
.L_hllc_use_left:
    movsd -104(%rbp), %xmm0  # rho_R
    movsd -344(%rbp), %xmm1  # S
    movsd -112(%rbp), %xmm2  # u_R
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd -352(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -360(%rbp)  # Us_0
    
.L_hllc_us_computed:
    # F = F_K + S * (Us - U_K)
    comisd %xmm2, -56(%rbp)
    je .L_hllc_flux_right
    
    # Use left fluxes and states
    movsd -208(%rbp), %xmm0  # F_L[0]
    movsd -360(%rbp), %xmm1  # Us_0
    movsd -48(%rbp), %xmm2   # U_L[0] = rho_L
    subsd %xmm2, %xmm1
    movsd -344(%rbp), %xmm2  # S
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -288(%rbp)
    jmp .L_hllc_done
    
.L_hllc_flux_right:
    movsd -248(%rbp), %xmm0  # F_R[0]
    movsd -360(%rbp), %xmm1  # Us_0
    movsd -104(%rbp), %xmm2  # U_R[0] = rho_R
    subsd %xmm2, %xmm1
    movsd -344(%rbp), %xmm2  # S
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -288(%rbp)
    
.L_hllc_done:
    # Simplified: use average
    movsd -208(%rbp), %xmm0
    addsd -248(%rbp), %xmm0
    mulsd const_0p5(%rip), %xmm0
    movsd %xmm0, -296(%rbp)
    movsd %xmm0, -304(%rbp)
    movsd %xmm0, -312(%rbp)
    movsd %xmm0, -320(%rbp)
    
    ret

.L_abs_double:
    movabsq $0x7fffffffffffffff, %rax
    movq %rax, %xmm15
    pand %xmm15, %xmm11
    ret

.L_max_neg:
    xorpd %xmm3, %xmm3
    movsd %xmm1, %xmm2
    subsd %xmm3, %xmm2
    maxsd %xmm3, %xmm2
    movsd %xmm2, %xmm1
    ret
