.globl spark_shockdetect
spark_shockdetect:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # Save n for later
    mov %rdi, %r14         # r14 = n
    
    # Allocate space for c array: (n+2)*8 bytes
    mov %rdi, %rax
    add $2, %rax
    imul $8, %rax
    sub %rax, %rsp
    mov %rsp, %r12         # r12 = pointer to c array
    
    # Phase 1: Compute c[j] for j = -1 to n
    mov $-1, %r13
.L_compute_c:
    cmp %r14, %r13
    jg .L_compute_c_done
    
    # Get address of cell j: q + 56*(j+1)
    mov %r13, %rax
    add $1, %rax
    imul $56, %rax
    add %rsi, %rax
    
    # Load density, pressure, gamma
    movsd (%rax), %xmm1
    movsd 32(%rax), %xmm2
    movsd 40(%rax), %xmm3
    
    # max(density, tiny)
    maxsd %xmm0, %xmm1
    
    # c = sqrt(gamma * pressure / max(density, tiny))
    mulsd %xmm2, %xmm3
    divsd %xmm1, %xmm3
    sqrtsd %xmm3, %xmm3
    
    # Store c[j] at r12 + (j+1)*8
    mov %r13, %rax
    add $1, %rax
    movsd %xmm3, (%r12, %rax, 8)
    
    inc %r13
    jmp .L_compute_c
    
.L_compute_c_done:
    
    # Phase 2: Main loop (i = 0 to n-1)
    xor %r13, %r13
    
.L_main:
    cmp %r14, %r13
    jge .L_main_done
    
    # Get p[i-1], p[i], p[i+1]
    mov %r13, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm1  # p[i-1]
    
    mov %r13, %rax
    add $1, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm2  # p[i]
    
    mov %r13, %rax
    add $2, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm3  # p[i+1]
    
    # pmin
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1
    
    # Get c[i-1], c[i], c[i+1]
    mov %r13, %rax
    movsd (%r12, %rax, 8), %xmm2   # c[i-1]
    
    mov %r13, %rax
    add $1, %rax
    movsd (%r12, %rax, 8), %xmm3   # c[i]
    
    mov %r13, %rax
    add $2, %rax
    movsd (%r12, %rax, 8), %xmm4   # c[i+1]
    
    # cmin
    minsd %xmm3, %xmm2
    minsd %xmm4, %xmm2
    
    # Get u[i-1], u[i+1]
    mov %r13, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 8(%rax), %xmm3   # u[i-1]
    
    mov %r13, %rax
    add $2, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 8(%rax), %xmm4   # u[i+1]
    
    # div = 0.5 * (u[i+1] - u[i-1])
    subsd %xmm3, %xmm4
    movsd .LC0(%rip), %xmm5
    mulsd %xmm5, %xmm4
    
    # Get p[i-1], p[i+1] for gradient
    mov %r13, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm5  # p[i-1]
    
    mov %r13, %rax
    add $2, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm6  # p[i+1]
    
    # grad = 0.5 * (p[i+1] - p[i-1])
    subsd %xmm5, %xmm6
    movsd .LC0(%rip), %xmm7
    mulsd %xmm7, %xmm6
    
    # |grad| = max(grad, -grad)
    movsd %xmm6, %xmm7
    xorpd %xmm5, %xmm5
    subsd %xmm7, %xmm5
    maxsd %xmm5, %xmm6
    
    # Check: grad >= 0.5 * pmin
    movsd .LC0(%rip), %xmm5
    mulsd %xmm5, %xmm1
    comisd %xmm1, %xmm6
    jb .L_not_shock
    
    # Check: -(0.1 * cmin) >= div
    movsd .LC1(%rip), %xmm5
    mulsd %xmm5, %xmm2
    xorpd %xmm3, %xmm3
    subsd %xmm2, %xmm3
    comisd %xmm4, %xmm3
    jb .L_not_shock
    
    # Both conditions true
    mov $1, %rax
    jmp .L_store_shock
    
.L_not_shock:
    xor %rax, %rax
    
.L_store_shock:
    mov %rax, (%rdx, %r13, 8)
    
    inc %r13
    jmp .L_main
    
.L_main_done:
    
    # Deallocate space for c array: (n+2)*8 bytes
    mov %r14, %rax
    imul $8, %rax
    add $16, %rax       # (n*8) + 16 = (n+2)*8
    add %rax, %rsp
    
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.LC0: .double 0.5
.LC1: .double 0.1
