.globl spark_shockdetect
.section .text
spark_shockdetect:
    # Arguments:
    # rdi = n (number of cells, at least 1)
    # rsi = q (pointer to primitive state, 7 doubles per cell)
    # xmm0 = tiny (positive)
    # rdx = shock (output array)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    movsd %xmm0, %xmm15      # xmm15 = tiny (preserved)
    mov %rdx, %r14           # r14 = shock
    
    # Allocate space for c array: 8 bytes * (n+2) doubles
    # We need c[-1], c[0], ..., c[n]
    mov %r12, %rax
    add $2, %rax             # rax = n + 2
    shl $3, %rax             # rax = (n+2) * 8
    sub %rax, %rsp           # Allocate on stack
    mov %rsp, %r15           # r15 = pointer to c[-1]
    
    # Calculate c values for all cells j = -1 to n
    mov $-1, %r8             # r8 = j, starting from -1
    
.calc_c_loop:
    cmp %r12, %r8            # Compare j with n
    jg .calc_c_done          # If j > n, done
    
    # Cell index in memory: cell j is at q[7*(j+1) + ...]
    # Density is at index 0, pressure at index 4, gamma at index 5
    mov %r8, %rax
    add $1, %rax             # rax = j + 1
    imul $7, %rax            # rax = 7*(j+1)
    
    # Load rho[j] = q[7*(j+1) + 0]
    movsd (%r13, %rax, 8), %xmm1  # xmm1 = rho[j]
    
    # Load p[j] = q[7*(j+1) + 4]
    movsd 32(%r13, %rax, 8), %xmm2  # xmm2 = p[j]
    
    # Load gamma[j] = q[7*(j+1) + 5]
    movsd 40(%r13, %rax, 8), %xmm3  # xmm3 = gamma[j]
    
    # Calculate c[j] = sqrt(gamma[j] * p[j] / max(rho[j], tiny))
    # max(rho[j], tiny)
    movsd %xmm15, %xmm4
    maxsd %xmm1, %xmm4       # xmm4 = max(rho[j], tiny)
    
    # gamma[j] * p[j]
    mulsd %xmm2, %xmm3       # xmm3 = gamma[j] * p[j]
    
    # Divide
    divsd %xmm4, %xmm3       # xmm3 = gamma[j] * p[j] / max(rho[j], tiny)
    
    # Square root
    sqrtsd %xmm3, %xmm3      # xmm3 = sqrt(...)
    
    # Store c[j] at r15 + (j+1)*8
    mov %r8, %rax
    add $1, %rax
    movsd %xmm3, (%r15, %rax, 8)
    
    inc %r8
    jmp .calc_c_loop
    
.calc_c_done:
    # Now process each cell i = 0 to n-1
    xor %r9, %r9             # r9 = i
    
.process_loop:
    cmp %r12, %r9            # Compare i with n
    jge .process_done        # If i >= n, done
    
    # Get indices for cells i-1, i, i+1
    mov %r9, %r10
    sub $1, %r10             # r10 = i - 1
    mov %r9, %r11            # r11 = i
    mov %r9, %rax
    add $1, %rax             # rax = i + 1
    
    # Load p[i-1], p[i], p[i+1]
    # p is at offset 4 in each cell
    mov %r10, %rbx
    add $1, %rbx
    imul $7, %rbx
    movsd 32(%r13, %rbx, 8), %xmm1  # xmm1 = p[i-1]
    
    mov %r11, %rbx
    add $1, %rbx
    imul $7, %rbx
    movsd 32(%r13, %rbx, 8), %xmm2  # xmm2 = p[i]
    
    mov %rax, %rbx
    add $1, %rbx
    imul $7, %rbx
    movsd 32(%r13, %rbx, 8), %xmm3  # xmm3 = p[i+1]
    
    # pmin = min(p[i-1], p[i], p[i+1])
    movsd %xmm1, %xmm4
    minsd %xmm2, %xmm4
    minsd %xmm3, %xmm4       # xmm4 = pmin
    
    # Load c[i-1], c[i], c[i+1]
    mov %r10, %rbx
    add $1, %rbx
    movsd (%r15, %rbx, 8), %xmm5  # xmm5 = c[i-1]
    
    mov %r11, %rbx
    add $1, %rbx
    movsd (%r15, %rbx, 8), %xmm6  # xmm6 = c[i]
    
    mov %rax, %rbx
    add $1, %rbx
    movsd (%r15, %rbx, 8), %xmm7  # xmm7 = c[i+1]
    
    # cmin = min(c[i-1], c[i], c[i+1])
    movsd %xmm5, %xmm8
    minsd %xmm6, %xmm8
    minsd %xmm7, %xmm8       # xmm8 = cmin
    
    # Load u[i-1], u[i+1]
    # u is at offset 1 in each cell
    mov %r10, %rbx
    add $1, %rbx
    imul $7, %rbx
    movsd 8(%r13, %rbx, 8), %xmm9   # xmm9 = u[i-1]
    
    mov %rax, %rbx
    add $1, %rbx
    imul $7, %rbx
    movsd 8(%r13, %rbx, 8), %xmm10  # xmm10 = u[i+1]
    
    # div = 0.5 * (u[i+1] - u[i-1])
    subsd %xmm9, %xmm10      # xmm10 = u[i+1] - u[i-1]
    movsd .half_const(%rip), %xmm11
    mulsd %xmm11, %xmm10     # xmm10 = 0.5 * (u[i+1] - u[i-1]) = div
    
    # grad = |0.5 * (p[i+1] - p[i-1])|
    subsd %xmm1, %xmm3       # xmm3 = p[i+1] - p[i-1]
    mulsd %xmm11, %xmm3      # xmm3 = 0.5 * (p[i+1] - p[i-1])
    
    # Take absolute value
    movsd %xmm3, %xmm12
    movsd .abs_mask(%rip), %xmm13
    andpd %xmm13, %xmm12     # xmm12 = grad = |0.5 * (p[i+1] - p[i-1])|
    
    # Check conditions:
    # shock[i] = 1 if grad >= 0.5 * pmin AND -(0.1 * cmin) >= div
    # else 0
    
    xor %r8, %r8             # r8 = result (default 0)
    
    # Check grad >= 0.5 * pmin
    movsd %xmm4, %xmm0
    mulsd %xmm11, %xmm0      # xmm0 = 0.5 * pmin
    comisd %xmm0, %xmm12     # Compare grad with 0.5 * pmin
    jb .condition_false       # If grad < 0.5 * pmin, skip
    
    # Check -(0.1 * cmin) >= div
    movsd .const_01(%rip), %xmm0
    mulsd %xmm8, %xmm0       # xmm0 = 0.1 * cmin
    
    movsd %xmm0, %xmm1
    movsd .neg_mask(%rip), %xmm2
    xorpd %xmm2, %xmm1       # xmm1 = -(0.1 * cmin)
    
    comisd %xmm10, %xmm1     # Compare -(0.1 * cmin) with div
    jb .condition_false       # If -(0.1 * cmin) < div, skip
    
    mov $1, %r8              # Set result to 1
    
.condition_false:
    # Store result in shock[i]
    mov %r8, (%r14, %r9, 8)
    
    inc %r9
    jmp .process_loop
    
.process_done:
    # Cleanup and return
    mov %r12, %rax
    add $2, %rax
    shl $3, %rax
    add %rax, %rsp           # Deallocate c array
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.half_const:
    .double 0.5
.const_01:
    .double 0.1
.abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
.neg_mask:
    .quad 0x8000000000000000
