.data
const_0_0:      .double 0.0
const_0_5:      .double 0.5
const_1_0:      .double 1.0
const_1e99:     .double 1e-99
const_1e36:     .double 1e-36
const_0_85:     .double 0.85
const_0_10:     .double 0.10
const_0_75:     .double 0.75
const_0_50:     .double 0.50
const_2_0:      .double 2.0
const_11_6:     .double 1.833333333333333
const_7_6:      .double 1.166666666666667
const_5_6:      .double 0.833333333333333
const_2_6:      .double 0.333333333333333
const_neg_1_6:  .double -0.166666666666667
const_13_12:    .double 1.083333333333333
const_1_4:      .double 0.25
const_0_1:      .double 0.1
const_0_3:      .double 0.3
const_0_6:      .double 0.6
abs_mask:       .quad 0x7fffffffffffffff

.globl ni_faceflux
.text

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $8192, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q
    mov %rdx, %r14              # shock
    mov %rcx, %r15              # hybrid
    mov %r8, %rbx               # flux
    
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    # ============ STEP 1: FLATTENING ============
    
    mov $-1, %r9                # c = -1
    lea -1080(%rbp), %r10       # flat array for coefficients
    
.flatten_loop:
    cmp %r12, %r9
    jg .flatten_done
    
    # Get pressures at c-2, c-1, c, c+1, c+2
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm0          # default coeff = 1.0
    
    mov %r9, %r11
    add $1, %r11
    imul $7, %r11
    movsd 32(%r13, %r11, 8), %xmm4  # p[c-2]
    
    mov %r9, %r11
    add $2, %r11
    imul $7, %r11
    movsd 32(%r13, %r11, 8), %xmm5  # p[c-1]
    
    mov %r9, %r11
    add $3, %r11
    imul $7, %r11
    movsd 32(%r13, %r11, 8), %xmm6  # p[c]
    movsd 40(%r13, %r11, 8), %xmm14 # gamma[c]
    movsd 8(%r13, %r11, 8), %xmm15  # u[c]
    
    mov %r9, %r11
    add $4, %r11
    imul $7, %r11
    movsd 32(%r13, %r11, 8), %xmm7  # p[c+1]
    movsd 8(%r13, %r11, 8), %xmm1   # u[c+1]
    
    mov %r9, %r11
    add $5, %r11
    imul $7, %r11
    movsd 32(%r13, %r11, 8), %xmm8  # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm7, %xmm2
    subsd %xmm5, %xmm2
    lea abs_mask(%rip), %rax
    movsd (%rax), %xmm3
    movddup %xmm3, %xmm3
    andpd %xmm3, %xmm2           # d = |p[c+1] - p[c-1]|
    
    # |p[c+2] - p[c-2]|
    movsd %xmm8, %xmm9
    subsd %xmm4, %xmm9
    andpd %xmm3, %xmm9
    
    # b = d / max(|p[c+2]-p[c-2]|, 1e-99)
    lea const_1e99(%rip), %rax
    movsd (%rax), %xmm10
    maxsd %xmm10, %xmm9
    movsd %xmm2, %xmm11
    divsd %xmm9, %xmm11          # b
    
    # z = d / (gamma * p[c])
    movsd %xmm14, %xmm9
    mulsd %xmm6, %xmm9
    movsd %xmm2, %xmm10
    divsd %xmm9, %xmm10          # z
    
    # Check if u[c+1] < u[c]
    movsd %xmm1, %xmm9
    subsd %xmm15, %xmm9
    
    lea const_0_0(%rip), %rax
    movsd (%rax), %xmm12
    
    ucomisd %xmm12, %xmm9
    jae .flat_not_compressed      # if u[c+1] - u[c] >= 0
    
    # Compressed case
    lea const_0_85(%rip), %rax
    movsd (%rax), %xmm9
    subsd %xmm11, %xmm9           # 0.85 - b
    
    lea const_0_10(%rip), %rax
    movsd (%rax), %xmm13
    divsd %xmm13, %xmm9
    maxsd %xmm12, %xmm9
    
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm13
    minsd %xmm13, %xmm9
    
    movsd %xmm9, %xmm0           # first expression
    
    lea const_0_75(%rip), %rax
    movsd (%rax), %xmm9
    subsd %xmm10, %xmm9           # 0.75 - z
    
    lea const_0_50(%rip), %rax
    movsd (%rax), %xmm13
    divsd %xmm13, %xmm9
    maxsd %xmm12, %xmm9
    minsd %xmm13, %xmm9
    
    maxsd %xmm0, %xmm9
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm13
    minsd %xmm13, %xmm9
    
    movsd %xmm9, %xmm0
    
.flat_not_compressed:
    mov %r9, %rax
    add $1, %rax
    movsd %xmm0, (%r10, %rax, 8)
    
    inc %r9
    jmp .flatten_loop
    
.flatten_done:
    
    # ============ STEP 2-3: RECONSTRUCTION AND RIEMANN ============
    
    xor %r9, %r9                 # f = 0
    
.face_loop:
    cmp %r12, %r9
    jg .face_done
    
    # Left cell: f-1, right cell: f
    mov %r9, %rax
    sub $1, %rax
    add $3, %rax
    imul $7, %rax
    
    # Left state
    movsd (%r13, %rax, 8), %xmm4   # rho_L
    movsd 8(%r13, %rax, 8), %xmm5  # u_L
    movsd 16(%r13, %rax, 8), %xmm6 # v_L
    movsd 24(%r13, %rax, 8), %xmm7 # w_L
    movsd 32(%r13, %rax, 8), %xmm8 # p_L
    movsd 48(%r13, %rax, 8), %xmm10 # e_L (internal energy per volume)
    
    # Right state
    mov %r9, %rax
    add $3, %rax
    imul $7, %rax
    
    movsd (%r13, %rax, 8), %xmm11  # rho_R
    movsd 8(%r13, %rax, 8), %xmm12 # u_R
    movsd 16(%r13, %rax, 8), %xmm13 # v_R
    movsd 24(%r13, %rax, 8), %xmm14 # w_R
    movsd 32(%r13, %rax, 8), %xmm15 # p_R
    
    # Check if tiny condition
    lea const_0_0(%rip), %rax
    movsd (%rax), %xmm0
    
    movsd -8(%rbp), %xmm1        # tiny
    
    mov %r9, %rax
    imul $5, %rax
    lea (%rbx, %rax, 8), %rsi
    
    # Simple check: if either density or pressure is too small, flux = 0
    comisd %xmm1, %xmm4
    jbe .tiny_flux
    comisd %xmm1, %xmm11
    jbe .tiny_flux
    comisd %xmm1, %xmm8
    jbe .tiny_flux
    comisd %xmm1, %xmm15
    jbe .tiny_flux
    
    # Compute conserved vectors
    # Left: (rho, rho*u, rho*v, rho*w, energy)
    movsd %xmm5, %xmm0
    mulsd %xmm0, %xmm0           # u^2
    movsd %xmm6, %xmm1
    mulsd %xmm1, %xmm1           # v^2
    addsd %xmm1, %xmm0
    movsd %xmm7, %xmm1
    mulsd %xmm1, %xmm1           # w^2
    addsd %xmm1, %xmm0
    
    lea const_0_5(%rip), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm4, %xmm0
    addsd %xmm10, %xmm0          # E_L = 0.5*rho*(u^2+v^2+w^2) + e
    
    # Physical flux from left state
    movsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1           # rho*u
    movsd %xmm1, (%rsi)
    
    movsd %xmm4, %xmm2
    movsd %xmm5, %xmm3
    mulsd %xmm3, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm8, %xmm3           # rho*u^2 + p
    movsd %xmm3, 8(%rsi)
    
    movsd %xmm4, %xmm2
    mulsd %xmm5, %xmm2
    mulsd %xmm6, %xmm2
    movsd %xmm2, 16(%rsi)
    
    movsd %xmm4, %xmm2
    mulsd %xmm5, %xmm2
    mulsd %xmm7, %xmm2
    movsd %xmm2, 24(%rsi)
    
    movsd %xmm0, %xmm2
    addsd %xmm8, %xmm2
    mulsd %xmm5, %xmm2           # (E + p)*u
    movsd %xmm2, 32(%rsi)
    
    jmp .face_next
    
.tiny_flux:
    movsd $0.0, %xmm0
    lea const_0_0(%rip), %rax
    movsd (%rax), %xmm0
    movsd %xmm0, (%rsi)
    movsd %xmm0, 8(%rsi)
    movsd %xmm0, 16(%rsi)
    movsd %xmm0, 24(%rsi)
    movsd %xmm0, 32(%rsi)
    
.face_next:
    inc %r9
    jmp .face_loop
    
.face_done:
    
    # ============ STEP 4: VISCOSITY ============
    
    movsd -32(%rbp), %xmm0       # cvisc
    lea const_0_0(%rip), %rax
    movsd (%rax), %xmm1
    comisd %xmm1, %xmm0
    je .visc_done
    
    xor %r9, %r9                 # f = 0
    
.visc_loop:
    cmp %r12, %r9
    jg .visc_done
    
    mov %r9, %rax
    sub $1, %rax
    add $3, %rax
    imul $7, %rax
    
    movsd (%r13, %rax, 8), %xmm4  # rho_A
    movsd 8(%r13, %rax, 8), %xmm5 # u_A
    movsd 16(%r13, %rax, 8), %xmm6 # v_A
    movsd 24(%r13, %rax, 8), %xmm7 # w_A
    movsd 48(%r13, %rax, 8), %xmm8 # e_A
    
    mov %r9, %rax
    add $3, %rax
    imul $7, %rax
    
    movsd (%r13, %rax, 8), %xmm9  # rho_B
    movsd 8(%r13, %rax, 8), %xmm10 # u_B
    movsd 16(%r13, %rax, 8), %xmm11 # v_B
    movsd 24(%r13, %rax, 8), %xmm12 # w_B
    movsd 48(%r13, %rax, 8), %xmm13 # e_B
    
    # nu = cvisc * max(u_A - u_B, 0)
    movsd %xmm5, %xmm2
    subsd %xmm10, %xmm2
    
    lea const_0_0(%rip), %rax
    movsd (%rax), %xmm3
    
    comisd %xmm3, %xmm2
    jb .no_visc_contrib
    
    movsd -32(%rbp), %xmm0       # cvisc
    mulsd %xmm0, %xmm2           # nu
    
    # Add viscous flux
    mov %r9, %rax
    imul $5, %rax
    lea (%rbx, %rax, 8), %rsi
    
    # rho difference
    movsd (%rsi), %xmm0
    movsd %xmm4, %xmm3
    subsd %xmm9, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, (%rsi)
    
    # rho*u difference
    movsd 8(%rsi), %xmm0
    movsd %xmm4, %xmm3
    mulsd %xmm5, %xmm3
    movsd %xmm9, %xmm1
    mulsd %xmm10, %xmm1
    subsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, 8(%rsi)
    
    # rho*v difference
    movsd 16(%rsi), %xmm0
    movsd %xmm4, %xmm3
    mulsd %xmm6, %xmm3
    movsd %xmm9, %xmm1
    mulsd %xmm11, %xmm1
    subsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, 16(%rsi)
    
    # rho*w difference
    movsd 24(%rsi), %xmm0
    movsd %xmm4, %xmm3
    mulsd %xmm7, %xmm3
    movsd %xmm9, %xmm1
    mulsd %xmm12, %xmm1
    subsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, 24(%rsi)
    
    # Energy difference
    movsd %xmm5, %xmm0
    mulsd %xmm0, %xmm0
    movsd %xmm6, %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm7, %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    lea const_0_5(%rip), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm4, %xmm0
    addsd %xmm8, %xmm0           # energy_A
    
    movsd %xmm10, %xmm3
    mulsd %xmm3, %xmm3
    movsd %xmm11, %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm3
    movsd %xmm12, %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm3
    
    lea const_0_5(%rip), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm3
    mulsd %xmm9, %xmm3
    addsd %xmm13, %xmm3          # energy_B
    
    subsd %xmm3, %xmm0
    
    movsd 32(%rsi), %xmm3
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm3
    movsd %xmm3, 32(%rsi)
    
.no_visc_contrib:
    inc %r9
    jmp .visc_loop
    
.visc_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $8192, %rsp
    pop %rbp
    ret
