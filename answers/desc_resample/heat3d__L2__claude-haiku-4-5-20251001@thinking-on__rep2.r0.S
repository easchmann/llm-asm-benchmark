.globl heat3d

heat3d:
    # Arguments (System V AMD64 ABI):
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer to double array)
    # rcx = B (pointer to double array)
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments in callee-saved registers
    mov %rsi, %r12          # r12 = n
    mov %rdx, %r13          # r13 = A
    mov %rcx, %r14          # r14 = B
    mov %rdi, %r15          # r15 = tsteps
    
    # Pre-compute n*n for stride calculations
    mov %r12, %r10
    imul %r12, %r10         # r10 = n*n
    
    xor %r11, %r11          # r11 = step counter
    
    # Main loop over timesteps
.step_loop:
    cmp %r15, %r11
    jge .exit
    
    # Phase 1: Compute B from A
    mov $1, %rax            # i = 1
    
.i_loop_ab:
    mov %r12, %rsi
    sub $1, %rsi            # rsi = n-1
    cmp %rsi, %rax
    jge .phase2
    
    mov $1, %rbx            # j = 1
    
.j_loop_ab:
    mov %r12, %rsi
    sub $1, %rsi
    cmp %rsi, %rbx
    jge .next_i_ab
    
    mov $1, %r8             # k = 1
    
.k_loop_ab:
    mov %r12, %rsi
    sub $1, %rsi
    cmp %rsi, %r8
    jge .next_j_ab
    
    # Compute linear index: (i*n + j)*n + k
    mov %rax, %r9
    imul %r12, %r9
    add %rbx, %r9
    imul %r12, %r9
    add %r8, %r9
    
    # Load center element A[i,j,k]
    movsd (%r13, %r9, 8), %xmm0
    
    # Load all 6 neighbors (with strides: n*n, n, 1)
    # A[i-1,j,k]
    mov %r9, %rsi
    sub %r10, %rsi
    movsd (%r13, %rsi, 8), %xmm1
    
    # A[i+1,j,k]
    mov %r9, %rsi
    add %r10, %rsi
    movsd (%r13, %rsi, 8), %xmm2
    
    # A[i,j-1,k]
    mov %r9, %rsi
    sub %r12, %rsi
    movsd (%r13, %rsi, 8), %xmm3
    
    # A[i,j+1,k]
    mov %r9, %rsi
    add %r12, %rsi
    movsd (%r13, %rsi, 8), %xmm4
    
    # A[i,j,k-1]
    mov %r9, %rsi
    sub $1, %rsi
    movsd (%r13, %rsi, 8), %xmm5
    
    # A[i,j,k+1]
    mov %r9, %rsi
    add $1, %rsi
    movsd (%r13, %rsi, 8), %xmm6
    
    # Sum neighbors: (i-1 + i+1) + (j-1 + j+1) + (k-1 + k+1)
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    # Multiply neighbors by 0.125
    movsd const_0125(%rip), %xmm7
    mulsd %xmm7, %xmm1
    
    # Multiply center by 0.25
    movsd const_025(%rip), %xmm7
    mulsd %xmm7, %xmm0
    
    # Add components: B[i,j,k] = 0.25*A + 0.125*neighbors
    addsd %xmm1, %xmm0
    
    # Store result in B[i,j,k]
    movsd %xmm0, (%r14, %r9, 8)
    
    add $1, %r8
    jmp .k_loop_ab
    
.next_j_ab:
    add $1, %rbx
    jmp .j_loop_ab
    
.next_i_ab:
    add $1, %rax
    jmp .i_loop_ab
    
    # Phase 2: Compute A from B
.phase2:
    mov $1, %rax            # i = 1
    
.i_loop_ba:
    mov %r12, %rsi
    sub $1, %rsi
    cmp %rsi, %rax
    jge .next_step
    
    mov $1, %rbx            # j = 1
    
.j_loop_ba:
    mov %r12, %rsi
    sub $1, %rsi
    cmp %rsi, %rbx
    jge .next_i_ba
    
    mov $1, %r8             # k = 1
    
.k_loop_ba:
    mov %r12, %rsi
    sub $1, %rsi
    cmp %rsi, %r8
    jge .next_j_ba
    
    # Compute linear index
    mov %rax, %r9
    imul %r12, %r9
    add %rbx, %r9
    imul %r12, %r9
    add %r8, %r9
    
    # Load center B[i,j,k]
    movsd (%r14, %r9, 8), %xmm0
    
    # Load neighbors from B
    mov %r9, %rsi
    sub %r10, %rsi
    movsd (%r14, %rsi, 8), %xmm1
    
    mov %r9, %rsi
    add %r10, %rsi
    movsd (%r14, %rsi, 8), %xmm2
    
    mov %r9, %rsi
    sub %r12, %rsi
    movsd (%r14, %rsi, 8), %xmm3
    
    mov %r9, %rsi
    add %r12, %rsi
    movsd (%r14, %rsi, 8), %xmm4
    
    mov %r9, %rsi
    sub $1, %rsi
    movsd (%r14, %rsi, 8), %xmm5
    
    mov %r9, %rsi
    add $1, %rsi
    movsd (%r14, %rsi, 8), %xmm6
    
    # Sum neighbors
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    # Multiply by 0.125
    movsd const_0125(%rip), %xmm7
    mulsd %xmm7, %xmm1
    
    # Multiply center by 0.25
    movsd const_025(%rip), %xmm7
    mulsd %xmm7, %xmm0
    
    # Add components
    addsd %xmm1, %xmm0
    
    # Store result in A[i,j,k]
    movsd %xmm0, (%r13, %r9, 8)
    
    add $1, %r8
    jmp .k_loop_ba
    
.next_j_ba:
    add $1, %rbx
    jmp .j_loop_ba
    
.next_i_ba:
    add $1, %rax
    jmp .i_loop_ba
    
.next_step:
    add $1, %r11
    jmp .step_loop
    
.exit:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.align 8
const_025:  .double 0.25
const_0125: .double 0.125
