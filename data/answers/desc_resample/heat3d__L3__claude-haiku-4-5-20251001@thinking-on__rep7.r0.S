.text
.globl heat3d
.type heat3d, @function
heat3d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer)
    # rcx = B (pointer)
    
    push %rbx
    push %r12
    push %r13
    push %r14
    
    mov %rsi, %r8      # r8 = n
    mov %rsi, %r9
    imul %r8, %r9      # r9 = n*n
    
    xor %r10, %r10     # r10 = tstep counter
    
.tstep_loop:
    cmp %r10, %rdi
    jge .exit_tstep_loop
    
    # Update B from A
    mov $1, %r11       # r11 = i
.loop_i_1:
    mov %r8, %r12
    sub $2, %r12       # r12 = n-2
    cmp %r12, %r11
    jg .exit_loop_i_1
    
    mov $1, %rbx       # rbx = j
.loop_j_1:
    cmp %r12, %rbx
    jg .exit_loop_j_1
    
    mov $1, %r13       # r13 = k
.loop_k_1:
    cmp %r12, %r13
    jg .exit_loop_k_1
    
    # Compute index = (i*n + j)*n + k
    mov %r11, %r14
    imul %r8, %r14
    add %rbx, %r14
    imul %r8, %r14
    add %r13, %r14
    
    # Load A[idx]
    movsd (%rdx, %r14, 8), %xmm0
    
    # Compute laplacian
    xorpd %xmm1, %xmm1
    
    # i-direction: A[idx-n*n] - 2*A[idx] + A[idx+n*n]
    mov %r14, %rax
    sub %r9, %rax
    movsd (%rdx, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm1
    
    mov %r14, %rax
    add %r9, %rax
    movsd (%rdx, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # j-direction: A[idx-n] - 2*A[idx] + A[idx+n]
    mov %r14, %rax
    sub %r8, %rax
    movsd (%rdx, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm1
    
    mov %r14, %rax
    add %r8, %rax
    movsd (%rdx, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # k-direction: A[idx-1] - 2*A[idx] + A[idx+1]
    mov %r14, %rax
    sub $1, %rax
    movsd (%rdx, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm1
    
    mov %r14, %rax
    add $1, %rax
    movsd (%rdx, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # B[idx] = A[idx] + 0.125 * laplacian
    movsd .const_0_125(%rip), %xmm3
    mulsd %xmm3, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rcx, %r14, 8)
    
    inc %r13
    jmp .loop_k_1
.exit_loop_k_1:
    inc %rbx
    jmp .loop_j_1
.exit_loop_j_1:
    inc %r11
    jmp .loop_i_1
.exit_loop_i_1:
    
    # Update A from B
    mov $1, %r11
.loop_i_2:
    mov %r8, %r12
    sub $2, %r12
    cmp %r12, %r11
    jg .exit_loop_i_2
    
    mov $1, %rbx
.loop_j_2:
    cmp %r12, %rbx
    jg .exit_loop_j_2
    
    mov $1, %r13
.loop_k_2:
    cmp %r12, %r13
    jg .exit_loop_k_2
    
    # Compute index
    mov %r11, %r14
    imul %r8, %r14
    add %rbx, %r14
    imul %r8, %r14
    add %r13, %r14
    
    # Load B[idx]
    movsd (%rcx, %r14, 8), %xmm0
    
    # Compute laplacian
    xorpd %xmm1, %xmm1
    
    # i-direction
    mov %r14, %rax
    sub %r9, %rax
    movsd (%rcx, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm1
    
    mov %r14, %rax
    add %r9, %rax
    movsd (%rcx, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # j-direction
    mov %r14, %rax
    sub %r8, %rax
    movsd (%rcx, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm1
    
    mov %r14, %rax
    add %r8, %rax
    movsd (%rcx, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # k-direction
    mov %r14, %rax
    sub $1, %rax
    movsd (%rcx, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm1
    
    mov %r14, %rax
    add $1, %rax
    movsd (%rcx, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # A[idx] = B[idx] + 0.125 * laplacian
    movsd .const_0_125(%rip), %xmm3
    mulsd %xmm3, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdx, %r14, 8)
    
    inc %r13
    jmp .loop_k_2
.exit_loop_k_2:
    inc %rbx
    jmp .loop_j_2
.exit_loop_j_2:
    inc %r11
    jmp .loop_i_2
.exit_loop_i_2:
    
    inc %r10
    jmp .tstep_loop
    
.exit_tstep_loop:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.align 8
.const_0_125:
    .double 0.125
