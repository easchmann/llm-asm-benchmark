.section .data
.align 8
const_0p125:    .double 0.125
const_0p25:     .double 0.25

.section .text
.globl heat3d

heat3d:
    # Arguments: rdi = tsteps, rsi = n, rdx = *A, rcx = *B
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Precompute strides
    mov %rsi, %r12      # r12 = n*8 (row stride)
    shl $3, %r12
    
    mov %rsi, %r13      # r13 = n*n*8 (plane stride)
    imul %rsi, %r13
    shl $3, %r13
    
    # Time step loop
    xor %r8, %r8        # r8 = step counter
    
.time_loop:
    cmp %rdi, %r8
    jge .exit
    
    # Determine direction: even = A->B, odd = B->A
    mov %r8, %r14
    and $1, %r14        # r14 = step & 1
    
    # Set source and destination
    mov %rdx, %r10      # r10 = A (default source)
    mov %rcx, %r11      # r11 = B (default destination)
    
    test %r14, %r14
    jz .compute
    
    # Odd step: swap
    mov %rcx, %r10      # r10 = B (source)
    mov %rdx, %r11      # r11 = A (destination)
    
.compute:
    # r10 = source array, r11 = destination array
    # rsi = n, r12 = n*8, r13 = n*n*8
    
    # Outer loop: i = 1 to n-2
    mov $1, %rax
    
.i_loop:
    lea -2(%rsi), %r14  # r14 = n - 2
    cmp %r14, %rax
    jg .time_step_done
    
    # Middle loop: j = 1 to n-2
    mov $1, %rbx
    
.j_loop:
    cmp %r14, %rbx
    jg .i_next
    
    # Inner loop: k = 1 to n-2
    mov $1, %rcx
    
.k_loop:
    cmp %r14, %rcx
    jg .j_next
    
    # Compute byte offset for (i,j,k)
    mov %rax, %r9       # r9 = i
    imul %rsi, %r9      # r9 = i*n
    add %rbx, %r9       # r9 = i*n + j
    imul %rsi, %r9      # r9 = (i*n + j)*n
    add %rcx, %r9       # r9 = (i*n + j)*n + k
    shl $3, %r9         # r9 = byte offset
    
    # Load 7 values: center, i±1, j±1, k±1
    movsd (%r10,%r9), %xmm0        # center
    
    mov %r9, %r15
    sub %r13, %r15                 # i-1 offset
    movsd (%r10,%r15), %xmm1       # i-1 value
    
    mov %r9, %r15
    add %r13, %r15                 # i+1 offset
    movsd (%r10,%r15), %xmm2       # i+1 value
    
    mov %r9, %r15
    sub %r12, %r15                 # j-1 offset
    movsd (%r10,%r15), %xmm3       # j-1 value
    
    mov %r9, %r15
    add %r12, %r15                 # j+1 offset
    movsd (%r10,%r15), %xmm4       # j+1 value
    
    mov %r9, %r15
    sub $8, %r15                   # k-1 offset
    movsd (%r10,%r15), %xmm5       # k-1 value
    
    mov %r9, %r15
    add $8, %r15                   # k+1 offset
    movsd (%r10,%r15), %xmm6       # k+1 value
    
    # Sum the neighbor values
    addsd %xmm2, %xmm1  # xmm1 = i-1 + i+1
    addsd %xmm4, %xmm3  # xmm3 = j-1 + j+1
    addsd %xmm6, %xmm5  # xmm5 = k-1 + k+1
    addsd %xmm3, %xmm1  # xmm1 += xmm3
    addsd %xmm5, %xmm1  # xmm1 = sum of all neighbors
    
    # Compute result: 0.25*center + 0.125*neighbor_sum
    # (This corresponds to: center + 0.125*(neighbors_sum - 6*center))
    movsd const_0p25(%rip), %xmm7
    mulsd %xmm7, %xmm0  # xmm0 *= 0.25
    
    movsd const_0p125(%rip), %xmm7
    mulsd %xmm7, %xmm1  # xmm1 *= 0.125
    
    addsd %xmm1, %xmm0  # xmm0 = result
    
    # Store result
    movsd %xmm0, (%r11,%r9)
    
    inc %rcx
    jmp .k_loop
    
.j_next:
    inc %rbx
    jmp .j_loop
    
.i_next:
    inc %rax
    jmp .i_loop
    
.time_step_done:
    inc %r8
    jmp .time_loop
    
.exit:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
