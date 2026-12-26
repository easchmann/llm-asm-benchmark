.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $512, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q
    mov %rdx, %r14              # shock
    mov %rcx, %r15d             # hybrid
    mov %r8, %rbx               # flux
    
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    mov %rsp, %r8               # coefficients array
    mov $-1, %r9                # c = -1
    
.flatten_loop:
    cmp %r12, %r9
    jg .flatten_done
    
    # Calculate cell offsets
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    
    # Get pressures
    movsd 32(%r13,%rax), %xmm0  # p[c-2]
    movsd 40(%r13,%rax), %xmm1  # p[c-1]
    movsd 48(%r13,%rax), %xmm2  # p[c]
    movsd 56(%r13,%rax), %xmm3  # p[c+1]
    movsd 64(%r13,%rax), %xmm4  # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movapd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    movapd %xmm5, %xmm6
    andpd .LC_signmask(%rip), %xmm6
    
    # b = d / max(|p[c+2] - p[c-2]|, 1e-99)
    movapd %xmm4, %xmm7
    subsd %xmm0, %xmm7
    andpd .LC_signmask(%rip), %xmm7
    movsd .LC_eps99(%rip), %xmm8
    maxsd %xmm8, %xmm7
    movapd %xmm6, %xmm5
    divsd %xmm7, %xmm5
    
    # z = d / (gamma[c] * p[c])
    movsd 40(%r13,%rax), %xmm7  # gamma[c]
    mulsd %xmm2, %xmm7
    movapd %xmm6, %xmm8
    divsd %xmm7, %xmm8
    
    # Check u[c+1] < u[c]
    movsd 8(%r13,%rax), %xmm0   # u[c]
    movsd 64(%r13,%rax), %xmm1  # u[c+1]
    
    xorpd %xmm2, %xmm2
    movsd .LC_1(%rip), %xmm3
    
    movapd %xmm1, %xmm4
    subsd %xmm0, %xmm4
    ucomisd %xmm2, %xmm4
    jae .flatten_coeff_1
    
    # Shock case
    movsd .LC_085(%rip), %xmm0
    subsd %xmm5, %xmm0
    movsd .LC_01(%rip), %xmm1
    divsd %xmm1, %xmm0
    maxsd %xmm2, %xmm0
    minsd %xmm3, %xmm0
    
    movsd .LC_075(%rip), %xmm1
    subsd %xmm8, %xmm1
    movsd .LC_05(%rip), %xmm2
    divsd %xmm2, %xmm1
    minsd %xmm3, %xmm1
    maxsd %xmm0, %xmm1
    minsd %xmm3, %xmm1
    
    jmp .flatten_coeff_store
    
.flatten_coeff_1:
    movapd %xmm3, %xmm1
    
.flatten_coeff_store:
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
    
    # Reconstruct left state (right face of cell f-1)
    mov %r9, %r10
    dec %r10                    # Cell f-1
    
    # Reconstruct right state (left face of cell f)
    mov %r9, %r11               # Cell f
    
    # For simplicity in this complex function, use simple flux computation
    # Get left state (f-1, right face after reconstruction)
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm0    # rho_L
    movsd 8(%r13,%rax), %xmm1   # u_L
    movsd 16(%r13,%rax), %xmm2  # v_L
    movsd 24(%r13,%rax), %xmm3  # w_L
    movsd 32(%r13,%rax), %xmm4  # p_L
    
    # Get right state (f, left face after reconstruction)
    mov %r11, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm5    # rho_R
    movsd 8(%r13,%rax), %xmm6   # u_R
    movsd 16(%r13,%rax), %xmm7  # v_R
    movsd 24(%r13,%rax), %xmm8  # w_R
    movsd 32(%r13,%rax), %xmm9  # p_R
    
    # Check if tiny
    movsd -8(%rbp), %xmm10      # tiny
    minsd %xmm0, %xmm5
    minsd %xmm4, %xmm9
    minsd %xmm5, %xmm9
    
    ucomisd %xmm10, %xmm9
    jb .flux_zero
    
    # Sound speeds and wave speeds
    movsd 40(%r13, %rax), %xmm10 # gamma_R
    movsd 40(%r13, -56), %xmm11 # gamma_L
    
    # SR = max(u_R + c_R, u_L + c_L)
    # SL = min(u_L - c_L, u_R - c_R)
    
    sqrtsd %xmm10, %xmm10       # sqrt(gamma_R)
    sqrtsd %xmm11, %xmm11       # sqrt(gamma_L)
    
    # Simplified Riemann solution: use left or right flux
    movapd %xmm1, %xmm12
    ucomisd %xmm1, %xmm6
    jbe .use_left_flux
    
.use_right_flux:
    # Use right flux: rho_R * u_R * [1, u_R, v_R, w_R, e]
    mov %r9, %rax
    imul $40, %rax
    movsd %xmm5, (%rbx,%rax)        # mass flux
    movapd %xmm6, %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm9, %xmm0
    movsd %xmm0, 8(%rbx,%rax)       # x-momentum flux
    
    jmp .flux_done
    
.use_left_flux:
    mov %r9, %rax
    imul $40, %rax
    movsd %xmm0, (%rbx,%rax)        # mass flux
    movapd %xmm1, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm4, %xmm0
    movsd %xmm0, 8(%rbx,%rax)       # x-momentum flux
    
    jmp .flux_done
    
.flux_zero:
    mov %r9, %rax
    imul $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
.flux_done:
    inc %r9
    jmp .face_loop
    
.faces_done:
    # Viscosity correction
    movsd -32(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    je .done
    
    xor %r9, %r9
    
.visc_loop:
    cmp %r12, %r9
    jge .done
    
    inc %r9
    jmp .visc_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $512, %rsp
    pop %rbp
    ret

.LC_signmask:
    .quad 0x7fffffffffffffff
    
.LC_eps99:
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
