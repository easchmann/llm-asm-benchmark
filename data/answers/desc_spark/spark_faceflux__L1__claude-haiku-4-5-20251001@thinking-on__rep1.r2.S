.globl spark_faceflux
.text

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $96, %rsp
    and $-16, %rsp
    
    # Save floating-point arguments
    movsd %xmm0, 0(%rsp)     # tiny
    movsd %xmm1, 8(%rsp)     # smalldens
    movsd %xmm2, 16(%rsp)    # smallpres
    movsd %xmm3, 24(%rsp)    # cvisc
    
    # Save integer arguments
    mov %rdi, %r12           # n
    mov %rsi, %r13           # q
    mov %rdx, %r14           # shock
    mov %rcx, %r15           # hybrid
    mov 16(%rbp), %rbx       # flux
    
    # Allocate: flat[n+2], right[(n+1)*7], left[(n+1)*7]
    mov %r12, %r8
    add $2, %r8              # n+2
    imul $8, %r8             # (n+2)*8 for flat
    mov %r8, %r9
    
    mov %r12, %r10
    add $1, %r10             # n+1
    imul $56, %r10           # (n+1)*56 for one of right/left
    imul $2, %r10            # 2*(n+1)*56 for both
    add %r10, %r8            # total allocation needed
    
    sub %r8, %rsp
    mov %rsp, %rcx           # flat array pointer
    lea (%rcx, %r9), %rdx    # right array pointer
    mov %r12, %r11
    add $1, %r11
    imul $56, %r11
    lea (%rdx, %r11), %rsi   # left array pointer
    
    # Step 1: Initialize flattening coefficient to 1.0
    movsd .const_one(%rip), %xmm7
    xor %r11, %r11           # counter
    mov %r12, %rax
    add $2, %rax             # n+2
.init_flat:
    cmp %rax, %r11
    jge .flat_init_done
    movsd %xmm7, (%rcx, %r11, 8)
    inc %r11
    jmp .init_flat
    
.flat_init_done:
    # Step 2: Compute flattening coefficients for cells c=-1..n
    mov $-1, %r11            # c
.flat_c_loop:
    cmp %r12, %r11
    jg .flat_loop_done
    
    movsd .const_one(%rip), %xmm4  # m = 1.0
    mov %r11, %r10
    sub $1, %r10             # j = c-1
    
.flat_j_loop:
    cmp %r11, %r10
    jg .flat_j_done
    add $2, %r10
    cmp %r11, %r10
    jg .flat_j_done
    sub $1, %r10
    
    # For cell j: compute beta, z, g and update m
    mov %r10, %rax
    add $4, %rax             # cell offset in q indexing
    
    # Get pressure values: p[j-1], p[j], p[j+1], p[j+2]
    mov %rax, %rbx
    sub $1, %rbx             # j-1
    imul $56, %rbx
    movsd 32(%r13, %rbx), %xmm0  # p[j-1]
    
    mov %rax, %rbx
    imul $56, %rbx
    movsd 32(%r13, %rbx), %xmm1  # p[j]
    
    mov %rax, %rbx
    add $1, %rbx             # j+1
    imul $56, %rbx
    movsd 32(%r13, %rbx), %xmm2  # p[j+1]
    
    mov %rax, %rbx
    add $2, %rbx             # j+2
    imul $56, %rbx
    movsd 32(%r13, %rbx), %xmm3  # p[j+2]
    
    # Compute |p[j+1] - p[j-1]|
    subsd %xmm0, %xmm2       # xmm2 = p[j+1] - p[j-1]
    movsd %xmm2, %xmm5
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6       # xmm6 = -xmm5
    maxsd %xmm5, %xmm6       # xmm6 = max(xmm5, -xmm5) = |xmm5|
    movsd %xmm6, %xmm5       # xmm5 = |p[j+1] - p[j-1]|
    
    # Compute |p[j+2] - p[j-2]|
    mov %rax, %rbx
    sub $2, %rbx             # j-2
    imul $56, %rbx
    movsd 32(%r13, %rbx), %xmm6  # p[j-2]
    subsd %xmm6, %xmm3       # xmm3 = p[j+2] - p[j-2]
    movsd %xmm3, %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm6, %xmm7       # xmm7 = -xmm6
    maxsd %xmm6, %xmm7       # xmm7 = |xmm6|
    movsd %xmm7, %xmm6       # xmm6 = |p[j+2] - p[j-2]|
    
    # beta = |p[j+1] - p[j-1]| / max(|p[j+2] - p[j-2]|, 1e-99)
    movsd .const_eps(%rip), %xmm7
    maxsd %xmm7, %xmm6       # max(|p[j+2]-p[j-2]|, 1e-99)
    movsd %xmm5, %xmm0       # xmm0 = |p[j+1] - p[j-1]|
    divsd %xmm6, %xmm0       # xmm0 = beta
    
    # Get gamma[j]
    mov %rax, %rbx
    imul $56, %rbx
    movsd 40(%r13, %rbx), %xmm6  # gamma[j]
    
    # Get p[j]
    mov %rax, %rbx
    imul $56, %rbx
    movsd 32(%r13, %rbx), %xmm7  # p[j]
    
    # z = |p[j+1] - p[j-1]| / (gamma[j] * p[j])
    movsd %xmm5, %xmm1      # |p[j+1] - p[j-1]|
    mulsd %xmm6, %xmm7      # gamma[j] * p[j]
    divsd %xmm7, %xmm1      # z
    
    # g = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
    movsd .const_0p85(%rip), %xmm7
    subsd %xmm0, %xmm7      # 0.85 - beta
    movsd .const_0p1(%rip), %xmm2  # 0.10
    divsd %xmm2, %xmm7      # (0.85 - beta) / 0.10
    
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm7      # max(0, ...)
    movsd .const_one(%rip), %xmm3
    minsd %xmm3, %xmm7      # min(1, ...)
    movsd %xmm7, %xmm2      # g
    
    # Check if u[j+1] < u[j-1]
    mov %rax, %rbx
    sub $1, %rbx
    imul $56, %rbx
    movsd 8(%r13, %rbx), %xmm3  # u[j-1]
    
    mov %rax, %rbx
    add $1, %rbx
    imul $56, %rbx
    movsd 8(%r13, %rbx), %xmm7  # u[j+1]
    
    comisd %xmm3, %xmm7     # u[j+1] < u[j-1]?
    jb .u_ascending
    
    # u[j+1] >= u[j-1]: g = 1
    movsd .const_one(%rip), %xmm2
    jmp .u_done
    
.u_ascending:
    # u[j+1] < u[j-1]: g = max(g, min(1, (0.75 - z) / (0.75 - 0.25)))
    movsd .const_0p75(%rip), %xmm3
    subsd %xmm1, %xmm3      # 0.75 - z
    movsd .const_0p5(%rip), %xmm6  # 0.50
    divsd %xmm6, %xmm3      # (0.75 - z) / 0.50
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm3
    movsd .const_one(%rip), %xmm6
    minsd %xmm6, %xmm3
    maxsd %xmm3, %xmm2      # g = max(g, ...)
    
.u_done:
    # m = min(m, g)
    minsd %xmm2, %xmm4
    
    inc %r10
    jmp .flat_j_loop
    
.flat_j_done:
    # Store flat[c] = m
    mov %r11, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm4, (%rcx, %rax)
    
    inc %r11
    jmp .flat_c_loop
    
.flat_loop_done:
    # Step 3-5: Face reconstruction, Riemann solver, and artificial viscosity
    # This would continue with reconstruction for each face and variable
    # Then Riemann solver for each face
    # Then artificial viscosity
    
    # For now, initialize flux to zero (placeholder)
    mov %r12, %r11
    add $1, %r11             # n+1 faces
    imul $40, %r11           # 5 components per face * 8 bytes
    xor %r10, %r10
    xorpd %xmm0, %xmm0
    
.zero_flux:
    cmp %r11, %r10
    jge .flux_zeroed
    movsd %xmm0, (%rbx, %r10)
    add $8, %r10
    jmp .zero_flux
    
.flux_zeroed:
    # Cleanup
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.const_one:
    .double 1.0
.const_eps:
    .double 1.0e-99
.const_0p1:
    .double 0.1
.const_0p5:
    .double 0.5
.const_0p75:
    .double 0.75
.const_0p85:
    .double 0.85
