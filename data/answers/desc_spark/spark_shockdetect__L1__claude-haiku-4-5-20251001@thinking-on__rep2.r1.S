.section .rodata
.align 8
half:       .double 0.5
point1:     .double 0.1
signmask:   .quad 0x7fffffffffffffff
negmask:    .quad 0x8000000000000000

.section .text
.globl spark_shockdetect
spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # Save parameters
    mov %rdi, %r12       # r12 = n
    mov %rsi, %r13      # r13 = q
    mov %rdx, %rbx      # rbx = shock
    
    # Allocate stack: (n+3)*8 bytes (8 for tiny + (n+2)*8 for c array)
    mov %r12, %rax
    add $3, %rax
    shl $3, %rax
    sub %rax, %rsp
    
    # Save tiny at (%rsp)
    movsd %xmm0, (%rsp)
    
    # Set r14 to point to c array
    lea 8(%rsp), %r14
    
    # ========== STEP 1: COMPUTE SPEED OF SOUND c[j] for j = -1 to n ==========
    mov $-1, %r10        # r10 = j
    
.speed_loop:
    cmp %r12, %r10
    jg .speed_done
    
    # Cell j offset in q: 56*(j+1) = 7*8*(j+1)
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax, %rax
    
    # Load rho[j] (offset 0), p[j] (offset 32), gamma[j] (offset 40)
    movsd (%r13, %rax), %xmm1
    movsd 32(%r13, %rax), %xmm2
    movsd 40(%r13, %rax), %xmm3
    
    # Load tiny
    movsd (%rsp), %xmm4
    
    # Compute max(rho[j], tiny)
    maxsd %xmm4, %xmm1
    
    # Compute c[j] = sqrt(gamma[j] * p[j] / max(rho[j], tiny))
    mulsd %xmm2, %xmm3
    divsd %xmm1, %xmm3
    sqrtsd %xmm3, %xmm3
    
    # Store c[j] at c array position [j+1]
    mov %r10, %rdx
    add $1, %rdx
    movsd %xmm3, (%r14, %rdx, 8)
    
    inc %r10
    jmp .speed_loop
    
.speed_done:
    # ========== STEP 2: COMPUTE SHOCK[i] for i = 0 to n-1 ==========
    xor %r10, %r10       # r10 = i
    
.cell_loop:
    cmp %r12, %r10
    jge .cell_done
    
    # Load data for cell i-1 (offset 56*i)
    mov %r10, %rax
    imul $56, %rax, %rax
    movsd (%r13, %rax), %xmm1
    movsd 8(%r13, %rax), %xmm7
    movsd 32(%r13, %rax), %xmm4
    movsd (%r14, %r10, 8), %xmm9   # c[i-1] at position i
    
    # Load data for cell i (offset 56*(i+1))
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax, %rax
    movsd (%r13, %rax), %xmm2
    movsd 8(%r13, %rax), %xmm8
    movsd 32(%r13, %rax), %xmm5
    mov %r10, %rdx
    add $1, %rdx
    movsd (%r14, %rdx, 8), %xmm10  # c[i] at position i+1
    
    # Load data for cell i+1 (offset 56*(i+2))
    mov %r10, %rax
    add $2, %rax
    imul $56, %rax, %rax
    movsd (%r13, %rax), %xmm3
    movsd 8(%r13, %rax), %xmm11
    movsd 32(%r13, %rax), %xmm6
    mov %r10, %rdx
    add $2, %rdx
    movsd (%r14, %rdx, 8), %xmm12  # c[i+1] at position i+2
    
    # Compute pmin = min(p[i-1], p[i], p[i+1])
    movsd %xmm4, %xmm13
    minsd %xmm5, %xmm13
    minsd %xmm6, %xmm13
    
    # Compute cmin = min(c[i-1], c[i], c[i+1])
    movsd %xmm9, %xmm14
    minsd %xmm10, %xmm14
    minsd %xmm12, %xmm14
    
    # Compute div = 0.5 * (u[i+1] - u[i-1])
    movsd %xmm11, %xmm0
    subsd %xmm7, %xmm0
    movsd half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    # Compute grad = |0.5 * (p[i+1] - p[i-1])|
    movsd %xmm6, %xmm2
    subsd %xmm4, %xmm2
    movsd half(%rip), %xmm1
    mulsd %xmm1, %xmm2
    # Absolute value: AND with signmask
    movq signmask(%rip), %r11
    movq %r11, %xmm1
    andpd %xmm1, %xmm2
    
    # Compute 0.5 * pmin
    movsd %xmm13, %xmm3
    movsd half(%rip), %xmm1
    mulsd %xmm1, %xmm3
    
    # Compute -0.1 * cmin
    movsd %xmm14, %xmm4
    movsd point1(%rip), %xmm1
    mulsd %xmm1, %xmm4
    movq negmask(%rip), %r11
    movq %r11, %xmm1
    xorpd %xmm1, %xmm4
    
    # Evaluate conditions: shock[i] = 1 if (grad >= 0.5*pmin AND -0.1*cmin >= div)
    xor %r11, %r11       # default: shock[i] = 0
    
    # Check: grad >= 0.5*pmin
    comisd %xmm3, %xmm2  # compare xmm2 (grad) with xmm3 (0.5*pmin)
    jb .next_cell        # if grad < 0.5*pmin, skip
    
    # Check: -0.1*cmin >= div
    comisd %xmm0, %xmm4  # compare xmm4 (-0.1*cmin) with xmm0 (div)
    jb .next_cell        # if -0.1*cmin < div, skip
    
    # Both conditions true
    mov $1, %r11
    
.next_cell:
    # Store shock[i]
    mov %r11, (%rbx, %r10, 8)
    
    inc %r10
    jmp .cell_loop
    
.cell_done:
    # Restore and return
    lea -32(%rbp), %rsp
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
