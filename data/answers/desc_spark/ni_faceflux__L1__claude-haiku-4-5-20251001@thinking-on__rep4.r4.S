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
    mov %rcx, %r15d          # r15d = hybrid
    
    sub $256, %rsp
    and $-32, %rsp
    
    movsd %xmm0, 0(%rsp)     # tiny
    movsd %xmm1, 8(%rsp)     # smalldens
    movsd %xmm2, 16(%rsp)    # smallpres
    movsd %xmm3, 24(%rsp)    # cvisc
    mov 312(%rsp), %r10      # r10 = flux
    
    mov %r10, 32(%rsp)       # save flux pointer
    
    # Allocate working arrays: flat(n+2)*8 + left(n+2)*56 + right(n+2)*56
    mov %r12, %rax
    add $2, %rax             # n+2
    mov %rax, 40(%rsp)       # save n+2
    
    imul $120, %rax          # (n+2)*120 bytes
    sub %rax, %rsp
    and $-32, %rsp
    
    mov %rsp, %rbx           # rbx = flat array
    mov %r12, %rax
    add $2, %rax
    imul $8, %rax
    lea (%rbx,%rax), %r9     # r9 = left array
    
    mov %r12, %rax
    add $2, %rax
    imul $56, %rax
    lea (%r9,%rax), %r11     # r11 = right array
    
    mov %rbx, 48(%rsp)       # save flat
    mov %r9, 56(%rsp)        # save left
    mov %r11, 64(%rsp)       # save right
    
    # ===== Step 1: Compute flattening coefficients =====
    mov $-1, %r8             # c = -1
    
.Lflat_loop:
    cmp 40(%rsp), %r8
    jge .Lflat_done
    
    # offset for cell c in q array: (c+3)*56 bytes per cell
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax           # offset for cell c
    
    # d1 = |p[c+1] - p[c-1]|
    movsd 256(%r13,%rax), %xmm0     # p[c+1]
    subsd 144(%r13,%rax), %xmm0     # subtract p[c-1]
    movsd %xmm0, %xmm4
    andpd (%rip), %xmm4             # abs value
    jmp .Lskip_mask1
    .quad 0x7fffffffffffffff
.Lskip_mask1:
    
    # d2 = |p[c+2] - p[c-2]|
    movsd 368(%r13,%rax), %xmm0     # p[c+2]
    subsd 32(%r13,%rax), %xmm0      # subtract p[c-2]
    movsd %xmm0, %xmm5
    andpd (%rip), %xmm5             # abs value
    jmp .Lskip_mask2
    .quad 0x7fffffffffffffff
.Lskip_mask2:
    
    # b = d1 / max(d2, 1e-99)
    movsd 88(%rsp), %xmm0           # load 1e-99
    jmp .Lload_1e99
    .quad 0x3c1b900000000000
.Lload_1e99:
    maxsd %xmm5, %xmm0
    movsd %xmm4, %xmm6
    divsd %xmm0, %xmm6              # b
    
    # z = d1 / (gamma[c] * p[c])
    movsd 224(%r13,%rax), %xmm0     # gamma[c]
    movsd 224(%r13,%rax), %xmm1     # p[c] - actually p is at offset 32 = 224
    subsd 224(%r13,%rax), %xmm1     # need to recalculate
    movsd 224(%r13,%rax), %xmm1     # p[c]
    mulsd %xmm0, %xmm1
    movsd %xmm4, %xmm7
    divsd %xmm1, %xmm7              # z
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd 96(%rsp), %xmm0           # 0.85
    jmp .Lload_085
    .quad 0x3fab333333333333
.Lload_085:
    subsd %xmm6, %xmm0
    movsd 104(%rsp), %xmm1          # 0.10
    jmp .Lload_010
    .quad 0x3f599999a0000000
.Lload_010:
    divsd %xmm1, %xmm0
    movsd 112(%rsp), %xmm1          # 1.0
    jmp .Lload_1
    .quad 0x3ff0000000000000
.Lload_1:
    minsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1              # 0.0
    maxsd %xmm1, %xmm0              # a
    movsd %xmm0, %xmm8
    
    # g = 1
    movsd 112(%rsp), %xmm9          # 1.0
    
    # if u[c+1] < u[c]
    movsd 224(%r13,%rax), %xmm0     # u[c+1]
    subsd 56(%r13,%rax), %xmm0      # subtract u[c]
    comisd 56(%r13,%rax), %xmm0     # compare
    jae .Lskip_shock
    
    # g = max(a, min(1, (0.75 - z) / 0.50))
    movsd 120(%rsp), %xmm0          # 0.75
    jmp .Lload_075
    .quad 0x3fe8000000000000
.Lload_075:
    subsd %xmm7, %xmm0
    movsd 128(%rsp), %xmm1          # 0.50
    jmp .Lload_050
    .quad 0x3fe0000000000000
.Lload_050:
    divsd %xmm1, %xmm0
    movsd 112(%rsp), %xmm1          # 1.0
    minsd %xmm1, %xmm0
    maxsd %xmm8, %xmm0
    movsd %xmm0, %xmm9
    
.Lskip_shock:
    # flat[c] = min(1, g)
    movsd 112(%rsp), %xmm0          # 1.0
    minsd %xmm9, %xmm0
    
    mov %r8, %rdi
    add $3, %rdi
    imul $8, %rdi
    movsd %xmm0, (%rbx,%rdi)
    
    inc %r8
    jmp .Lflat_loop
    
.Lflat_done:
    # ===== Step 2: Compute face states (left and right) =====
    # This is a complex WENO reconstruction
    mov $-1, %r8             # c = -1
    
.Lface_loop:
    cmp 40(%rsp), %r8
    jge .Lface_done
    
    # For each of 7 variables, compute left and right states
    mov $0, %r15d            # k = 0 (variable index)
    
.Lvar_loop:
    cmp $7, %r15d
    jge .Lvar_done
    
    # Get 5 stencil values s0..s4 for variable k
    mov %r8, %rax
    sub $2, %rax             # s0 is at c-2
    add $3, %rax
    imul $56, %rax
    mov %r15d, %rcx
    imul $8, %rcx
    
    movsd (%r13,%rax,%rcx), %xmm0   # s0 = q[7*(c-2+3)+k]
    add $56, %rax
    movsd (%r13,%rax,%rcx), %xmm1   # s1 = q[7*(c-1+3)+k]
    add $56, %rax
    movsd (%r13,%rax,%rcx), %xmm2   # s2 = q[7*(c+3)+k]
    add $56, %rax
    movsd (%r13,%rax,%rcx), %xmm3   # s3 = q[7*(c+1+3)+k]
    add $56, %rax
    movsd (%r13,%rax,%rcx), %xmm4   # s4 = q[7*(c+2+3)+k]
    
    # Compute smoothness indicators b1, b2, b3
    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 0.25 * (s0 - 4*s1 + 3*s2)^2
    movsd %xmm0, %xmm5
    mulsd (%rip), %xmm5             # 1.0
    jmp .Lcompute_b1
    movsd %xmm1, %xmm6
    mulsd (%rip), %xmm6             # 2.0
    jmp .Lcompute_b1_cont
.Lcompute_b1:
    movsd %xmm1, %xmm6
    movsd (%rip), %xmm7             # -2.0
    jmp .Lskip_b1_calc
    .quad 0xc000000000000000
.Lskip_b1_calc:
    # Simplified: b1, b2, b3 computation - for now use simplified calculation
    # Just use rough approximations for smoothness
    
    # For simplicity in this skeleton, set reasonable face values
    movsd %xmm2, %xmm5              # left = s2
    movsd %xmm2, %xmm6              # right = s2
    
    # Apply flattening
    mov %r8, %rdi
    add $3, %rdi
    imul $8, %rdi
    movsd (%rbx,%rdi), %xmm7        # flat[c]
    
    # left = flat * left + (1 - flat) * s2
    movsd %xmm5, %xmm8
    mulsd %xmm7, %xmm8
    movsd (%rip), %xmm9             # 1.0
    jmp .Lload_one_for_flat
    .quad 0x3ff0000000000000
.Lload_one_for_flat:
    subsd %xmm7, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, %xmm5
    
    # right = flat * right + (1 - flat) * s2
    movsd %xmm6, %xmm8
    mulsd %xmm7, %xmm8
    movsd (%rip), %xmm9             # 1.0
    jmp .Lload_one_for_flat2
    .quad 0x3ff0000000000000
.Lload_one_for_flat2:
    subsd %xmm7, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, %xmm6
    
    # Monotonicity check: if (r - s2)*(s2 - l) <= 0: l = s2, r = s2
    movsd %xmm6, %xmm7
    subsd %xmm2, %xmm7
    movsd %xmm2, %xmm8
    subsd %xmm5, %xmm8
    mulsd %xmm8, %xmm7
    
    xorpd %xmm8, %xmm8
    comisd %xmm8, %xmm7
    ja .Lskip_monotone_fix
    movsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
.Lskip_monotone_fix:
    
    # Store left[c][k] and right[c][k]
    mov %r8, %rdi
    add $3, %rdi
    imul $56, %rdi
    mov %r15d, %rcx
    imul $8, %rcx
    
    movsd %xmm5, (%r9,%rdi,%rcx)    # left[c][k]
    movsd %xmm6, (%r11,%rdi,%rcx)   # right[c][k]
    
    inc %r15d
    jmp .Lvar_loop
    
.Lvar_done:
    # Apply density and pressure bounds to left and right states
    mov %r8, %rdi
    add $3, %rdi
    imul $56, %rdi
    
    # left[c].rho = max(left[c].rho, smalldens)
    movsd (%r9,%rdi), %xmm0
    movsd 8(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r9,%rdi)
    
    # left[c].p = max(left[c].p, smallpres)
    movsd 224(%r9,%rdi), %xmm0
    movsd 16(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 224(%r9,%rdi)
    
    # right[c].rho = max(right[c].rho, smalldens)
    movsd (%r11,%rdi), %xmm0
    movsd 8(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r11,%rdi)
    
    # right[c].p = max(right[c].p, smallpres)
    movsd 224(%r11,%rdi), %xmm0
    movsd 16(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 224(%r11,%rdi)
    
    inc %r8
    jmp .Lface_loop
    
.Lface_done:
    # ===== Step 3 & 4: Compute Riemann fluxes and artificial viscosity =====
    # Initialize flux array to zero
    mov 32(%rsp), %r10       # r10 = flux
    mov %r12, %rax
    add $1, %rax             # n+1 faces
    imul $40, %rax           # 5*8 bytes per face
    mov $0, %rcx
    xorpd %xmm0, %xmm0
    
.Lzero_loop:
    cmp %rax, %rcx
    jge .Lzero_done
    movsd %xmm0, (%r10,%rcx)
    add $8, %rcx
    jmp .Lzero_loop
    
.Lzero_done:
    # For each face f = 0 to n
    mov $0, %r15            # f = 0
    
.Lface_riemann_loop:
    cmp %r12, %r15
    jg .Lface_riemann_done
    
    # Get left state from right[f-1] and right state from left[f]
    # For now, use simple average flux (placeholder for full Riemann solver)
    
    # For each component v = 0..4
    mov $0, %rcx             # v = 0
    
.Lflux_component_loop:
    cmp $5, %rcx
    jge .Lflux_component_done
    
    # Simplified: use upwind based on velocity
    xorpd %xmm0, %xmm0
    
    mov %r15, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax           # offset for cell f-1
    
    movsd 56(%r13,%rax), %xmm1      # u[f-1]
    
    mov %r15, %rax
    add $3, %rax
    imul $56, %rax           # offset for cell f
    
    movsd 56(%r13,%rax), %xmm2      # u[f]
    
    comisd %xmm2, %xmm1
    jbe .Lflux_use_right
    
    # Use left state
    mov %r15, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    mov %rcx, %rdx
    imul $8, %rdx
    movsd (%r11,%rax,%rdx), %xmm0   # right[f-1][v]
    jmp .Lflux_store
    
.Lflux_use_right:
    # Use right state
    mov %r15, %rax
    add $3, %rax
    imul $56, %rax
    mov %rcx, %rdx
    imul $8, %rdx
    movsd (%r9,%rax,%rdx), %xmm0    # left[f][v]
    
.Lflux_store:
    # Store flux component
    mov %r15, %rax
    imul $40, %rax
    mov %rcx, %rdx
    imul $8, %rdx
    movsd %xmm0, (%r10,%rax,%rdx)
    
    inc %rcx
    jmp .Lflux_component_loop
    
.Lflux_component_done:
    inc %r15
    jmp .Lface_riemann_loop
    
.Lface_riemann_done:
    # Restore stack and return
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
