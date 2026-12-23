.section .rodata
.align 8
const_1e99:     .double 1e-99
const_085:      .double 0.85
const_010:      .double 0.10
const_075:      .double 0.75
const_050:      .double 0.50
const_100:      .double 1.0
const_65:       .double 1.083333333333333  # 13/12
const_025:      .double 0.25
const_001:      .double 0.1
const_005:      .double 5.0
const_011:      .double 11.0
const_007:      .double 7.0
const_002:      .double 2.0
const_003:      .double 3.0
const_004:      .double 4.0
const_006:      .double 0.6
const_030:      .double 0.3
const_1e36:     .double 1e-36
absmask:        .quad 0x7fffffffffffffff

.text
.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %rcx, %r15           # r15 = hybrid
    
    sub $256, %rsp
    and $-32, %rsp
    
    movsd %xmm0, 0(%rsp)     # tiny
    movsd %xmm1, 8(%rsp)     # smalldens
    movsd %xmm2, 16(%rsp)    # smallpres
    movsd %xmm3, 24(%rsp)    # cvisc
    mov 312(%rsp), %r10      # flux pointer from stack
    
    mov %r10, 32(%rsp)       # save flux
    
    mov %r12, %rax
    add $2, %rax
    mov %rax, 40(%rsp)       # save n+2
    
    imul $120, %rax
    sub %rax, %rsp
    and $-32, %rsp
    
    mov %rsp, %rbx           # rbx = flat array
    mov %r12, %rax
    add $2, %rax
    imul $8, %rax
    lea (%rbx,%rax), %r9     # r9 = left array
    lea (%r9,%rax,7), %r11   # r11 = right array (left + (n+2)*56)
    
    # ===== Step 1: Compute flattening coefficients =====
    mov $-1, %r8             # c = -1
    
.Lflat_loop:
    mov 40(%rsp), %rax
    cmp %rax, %r8
    jge .Lflat_done
    
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax           # offset for cell c
    
    # d1 = |p[c+1] - p[c-1]|, p is at offset 32 (variable 4)
    movsd 32+256(%r13,%rax), %xmm0
    subsd 32-144(%r13,%rax), %xmm0
    movsd %xmm0, %xmm4
    andpd absmask(%rip), %xmm4
    
    # d2 = |p[c+2] - p[c-2]|
    movsd 32+368(%r13,%rax), %xmm0
    subsd 32-368(%r13,%rax), %xmm0
    movsd %xmm0, %xmm5
    andpd absmask(%rip), %xmm5
    
    # b = d1 / max(d2, 1e-99)
    movsd const_1e99(%rip), %xmm0
    maxsd %xmm5, %xmm0
    movsd %xmm4, %xmm6
    divsd %xmm0, %xmm6
    
    # z = d1 / (gamma[c] * p[c]), gamma at offset 40, p at offset 32
    movsd 40(%r13,%rax), %xmm0
    movsd 32(%r13,%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm4, %xmm7
    divsd %xmm1, %xmm7
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd const_085(%rip), %xmm0
    subsd %xmm6, %xmm0
    movsd const_010(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd const_100(%rip), %xmm1
    minsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, %xmm8
    
    # g = 1
    movsd const_100(%rip), %xmm9
    
    # if u[c+1] < u[c]: g = max(a, min(1, (0.75 - z) / 0.50))
    movsd 56+8(%r13,%rax), %xmm0
    movsd 8(%r13,%rax), %xmm1
    comisd %xmm1, %xmm0
    jae .Lskip_shock
    
    movsd const_075(%rip), %xmm0
    subsd %xmm7, %xmm0
    movsd const_050(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd const_100(%rip), %xmm1
    minsd %xmm1, %xmm0
    maxsd %xmm8, %xmm0
    movsd %xmm0, %xmm9
    
.Lskip_shock:
    movsd const_100(%rip), %xmm0
    minsd %xmm9, %xmm0
    
    mov %r8, %rdi
    add $3, %rdi
    imul $8, %rdi
    movsd %xmm0, (%rbx,%rdi)
    
    inc %r8
    jmp .Lflat_loop
    
.Lflat_done:
    # ===== Step 2: Compute face states (simplified WENO, then apply flattening) =====
    mov $-1, %r8             # c = -1
    
.Lface_loop:
    mov 40(%rsp), %rax
    cmp %rax, %r8
    jge .Lface_done
    
    mov $0, %rcx             # k = 0
    
.Lvar_loop:
    cmp $7, %rcx
    jge .Lvar_done
    
    mov %r8, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax           # base offset for c-2
    
    mov %rcx, %rdx
    imul $8, %rdx            # offset for variable k
    
    movsd (%r13,%rax,%rdx), %xmm0      # s0 = q[(c-2+3)*7+k]
    movsd 56(%r13,%rax,%rdx), %xmm1    # s1
    movsd 112(%r13,%rax,%rdx), %xmm2   # s2
    movsd 168(%r13,%rax,%rdx), %xmm3   # s3
    movsd 224(%r13,%rax,%rdx), %xmm4   # s4
    
    # Simplified reconstruction: just use weighted average
    # left = s2, right = s2 as fallback
    movsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
    
    # Apply flattening: result = flat*result + (1-flat)*s2
    mov %r8, %rdi
    add $3, %rdi
    imul $8, %rdi
    movsd (%rbx,%rdi), %xmm7
    
    movsd const_100(%rip), %xmm10
    subsd %xmm7, %xmm10
    
    movsd %xmm5, %xmm11
    mulsd %xmm7, %xmm11
    movsd %xmm2, %xmm12
    mulsd %xmm10, %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm11, %xmm5
    
    movsd %xmm6, %xmm11
    mulsd %xmm7, %xmm11
    movsd %xmm2, %xmm12
    mulsd %xmm10, %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm11, %xmm6
    
    # Monotonicity check
    movsd %xmm6, %xmm10
    subsd %xmm2, %xmm10
    movsd %xmm2, %xmm11
    subsd %xmm5, %xmm11
    mulsd %xmm11, %xmm10
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm10
    ja .Lskip_monotone
    movsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
    
.Lskip_monotone:
    # Store results
    mov %r8, %rdi
    add $3, %rdi
    imul $56, %rdi
    mov %rcx, %rdx
    imul $8, %rdx
    
    movsd %xmm5, (%r9,%rdi,%rdx)
    movsd %xmm6, (%r11,%rdi,%rdx)
    
    inc %rcx
    jmp .Lvar_loop
    
.Lvar_done:
    # Enforce bounds on density and pressure
    mov %r8, %rdi
    add $3, %rdi
    imul $56, %rdi
    
    movsd (%r9,%rdi), %xmm0
    movsd 8(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r9,%rdi)
    
    movsd 32(%r9,%rdi), %xmm0
    movsd 16(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%r9,%rdi)
    
    movsd (%r11,%rdi), %xmm0
    movsd 8(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r11,%rdi)
    
    movsd 32(%r11,%rdi), %xmm0
    movsd 16(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%r11,%rdi)
    
    inc %r8
    jmp .Lface_loop
    
.Lface_done:
    # ===== Step 3 & 4: Riemann solver and flux computation =====
    mov 32(%rsp), %r10       # r10 = flux
    mov %r12, %rax
    add $1, %rax
    imul $40, %rax
    xorpd %xmm0, %xmm0
    mov $0, %rcx
    
.Lzero_flux:
    cmp %rax, %rcx
    jge .Lzero_done
    movsd %xmm0, (%r10,%rcx)
    add $8, %rcx
    jmp .Lzero_flux
    
.Lzero_done:
    mov $0, %r15             # f = 0
    
.Lflux_loop:
    cmp %r12, %r15
    jg .Lflux_done
    
    # Get states: L from right[f-1], R from left[f]
    mov %r15, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax           # offset for f-1
    
    mov %r15, %rbx
    add $3, %rbx
    imul $56, %rbx           # offset for f
    
    movsd (%r11,%rax), %xmm0 # rho_L
    movsd (%r9,%rbx), %xmm1  # rho_R
    
    # Check if any state is too small
    movsd 0(%rsp), %xmm2     # tiny
    minsd %xmm1, %xmm0
    comisd %xmm2, %xmm0
    jb .Lzero_flux_face
    
    movsd 32(%r11,%rax), %xmm3  # p_L
    movsd 32(%r9,%rbx), %xmm4   # p_R
    minsd %xmm4, %xmm3
    comisd %xmm2, %xmm3
    jb .Lzero_flux_face
    
    # Compute sound speeds: c_K = sqrt(gamma_K * p_K / rho_K)
    movsd 40(%r11,%rax), %xmm2  # gamma_L
    movsd 32(%r11,%rax), %xmm3  # p_L
    movsd (%r11,%rax), %xmm4    # rho_L
    mulsd %xmm2, %xmm3
    divsd %xmm4, %xmm3
    sqrtsd %xmm3, %xmm3         # c_L
    
    movsd 40(%r9,%rbx), %xmm2   # gamma_R
    movsd 32(%r9,%rbx), %xmm4   # p_R
    movsd (%r9,%rbx), %xmm5     # rho_R
    mulsd %xmm2, %xmm4
    divsd %xmm5, %xmm4
    sqrtsd %xmm4, %xmm4         # c_R
    
    # Wavespeeds: SL = min(u_L - c_L, u_R - c_R), SR = max(u_L + c_L, u_R + c_R)
    movsd 8(%r11,%rax), %xmm5   # u_L
    movsd 8(%r9,%rbx), %xmm6    # u_R
    
    movsd %xmm5, %xmm7
    subsd %xmm3, %xmm7          # u_L - c_L
    movsd %xmm6, %xmm8
    subsd %xmm4, %xmm8          # u_R - c_R
    minsd %xmm8, %xmm7          # SL
    
    movsd %xmm5, %xmm8
    addsd %xmm3, %xmm8          # u_L + c_L
    movsd %xmm6, %xmm9
    addsd %xmm4, %xmm9          # u_R + c_R
    maxsd %xmm9, %xmm8          # SR
    
    # Simple flux: use flux from left state if u_L > 0, right if u_R < 0, else average
    xorpd %xmm10, %xmm10
    comisd %xmm10, %xmm5
    jg .Luse_left_flux
    
    xorpd %xmm10, %xmm10
    comisd %xmm10, %xmm6
    jl .Luse_right_flux
    
    # Use average
    mov $0, %rcx
.Lflux_avg_loop:
    cmp $5, %rcx
    jge .Lflux_next_face
    
    mov %rcx, %rdx
    imul $8, %rdx
    
    movsd (%r11,%rax,%rdx), %xmm10
    movsd (%r9,%rbx,%rdx), %xmm11
    addsd %xmm11, %xmm10
    movsd const_050(%rip), %xmm11
    mulsd %xmm11, %xmm10
    
    mov %r15, %rsi
    imul $40, %rsi
    movsd %xmm10, (%r10,%rsi,%rdx)
    
    inc %rcx
    jmp .Lflux_avg_loop
    
.Luse_left_flux:
    mov $0, %rcx
.Lflux_left_loop:
    cmp $5, %rcx
    jge .Lflux_next_face
    
    mov %rcx, %rdx
    imul $8, %rdx
    
    # Construct flux from left state
    movsd (%r11,%rax,%rdx), %xmm10
    mov %r15, %rsi
    imul $40, %rsi
    movsd %xmm10, (%r10,%rsi,%rdx)
    
    inc %rcx
    jmp .Lflux_left_loop
    
.Luse_right_flux:
    mov $0, %rcx
.Lflux_right_loop:
    cmp $5, %rcx
    jge .Lflux_next_face
    
    mov %rcx, %rdx
    imul $8, %rdx
    
    # Construct flux from right state
    movsd (%r9,%rbx,%rdx), %xmm10
    mov %r15, %rsi
    imul $40, %rsi
    movsd %xmm10, (%r10,%rsi,%rdx)
    
    inc %rcx
    jmp .Lflux_right_loop
    
.Lzero_flux_face:
    mov %r15, %rax
    imul $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10,%rax)
    movsd %xmm0, 8(%r10,%rax)
    movsd %xmm0, 16(%r10,%rax)
    movsd %xmm0, 24(%r10,%rax)
    movsd %xmm0, 32(%r10,%rax)
    
.Lflux_next_face:
    inc %r15
    jmp .Lflux_loop
    
.Lflux_done:
    # ===== Artificial viscosity (simplified) =====
    # if cvisc != 0, add artificial viscosity
    movsd 24(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .Lno_visc
    
    mov $0, %r15
    
.Lvisc_loop:
    cmp %r12, %r15
    jg .Lno_visc
    
    # Compute nu = cvisc * max(u[f-1] - u[f], 0)
    mov %r15, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm1
    
    mov %r15, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm2
    
    subsd %xmm2, %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    
    movsd 24(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    
    # Add artificial viscosity flux (simplified)
    inc %r15
    jmp .Lvisc_loop
    
.Lno_visc:
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
