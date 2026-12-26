.globl heat3d

.text
heat3d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A (double*)
    # rcx = B (double*)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    
    # Save arguments
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %r15        # r15 = B
    
    # Check if tsteps <= 0
    test %r12, %r12
    jle .done
    
    # Precompute n*n for indexing
    mov %r13, %rax
    imul %r13, %rax       # rax = n*n
    mov %rax, -8(%rbp)    # save n*n
    
    xor %r8, %r8          # r8 = current timestep counter
    
.timestep_loop:
    cmp %r8, %r12
    jle .done
    
    # Update B from A
    mov $1, %r9           # i = 1
.loop_i_ab:
    cmp %r13, %r9
    jge .after_ab
    sub $1, %rcx          # rcx = n - 1 (for boundary check)
    cmp %r9, %rcx
    add $1, %rcx          # restore rcx
    jle .after_ab
    
    mov $1, %r10          # j = 1
.loop_j_ab:
    cmp %r13, %r10
    jge .next_i_ab
    mov %r13, %rax
    sub $1, %rax
    cmp %r10, %rax
    jle .next_i_ab
    
    mov $1, %r11          # k = 1
.loop_k_ab:
    cmp %r13, %r11
    jge .next_j_ab
    mov %r13, %rax
    sub $1, %rax
    cmp %r11, %rax
    jle .next_j_ab
    
    # Calculate index: (i*n + j)*n + k
    mov %r9, %rax
    imul %r13, %rax       # i*n
    add %r10, %rax        # i*n + j
    imul %r13, %rax       # (i*n + j)*n
    add %r11, %rax        # (i*n + j)*n + k
    
    # Load A[i,j,k]
    movsd (%r14,%rax,8), %xmm0
    
    # Compute sum of neighbors
    movsd %xmm0, %xmm1    # xmm1 = A[i,j,k]
    
    # Add A[i-1,j,k]
    mov %r9, %rax
    sub $1, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r14,%rax,8), %xmm2
    addsd %xmm2, %xmm1
    
    # Add A[i+1,j,k]
    mov %r9, %rax
    add $1, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r14,%rax,8), %xmm2
    addsd %xmm2, %xmm1
    
    # Subtract 2*A[i,j,k]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r14,%rax,8), %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    
    # Add A[i,j-1,k]
    mov %r9, %rax
    imul %r13, %rax
    mov %r10, %rbx
    sub $1, %rbx
    add %rbx, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r14,%rax,8), %xmm2
    addsd %xmm2, %xmm1
    
    # Add A[i,j+1,k]
    mov %r9, %rax
    imul %r13, %rax
    mov %r10, %rbx
    add $1, %rbx
    add %rbx, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r14,%rax,8), %xmm2
    addsd %xmm2, %xmm1
    
    # Subtract 2*A[i,j,k]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r14,%rax,8), %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    
    # Add A[i,j,k-1]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    mov %r11, %rbx
    sub $1, %rbx
    add %rbx, %rax
    movsd (%r14,%rax,8), %xmm2
    addsd %xmm2, %xmm1
    
    # Add A[i,j,k+1]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    mov %r11, %rbx
    add $1, %rbx
    add %rbx, %rax
    movsd (%r14,%rax,8), %xmm2
    addsd %xmm2, %xmm1
    
    # Subtract 2*A[i,j,k]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r14,%rax,8), %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    
    # Multiply by 0.125
    movsd .LC0(%rip), %xmm2
    mulsd %xmm2, %xmm1
    
    # Add A[i,j,k]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r14,%rax,8), %xmm2
    addsd %xmm2, %xmm1
    
    # Store in B[i,j,k]
    movsd %xmm1, (%r15,%rax,8)
    
    inc %r11
    jmp .loop_k_ab
    
.next_j_ab:
    inc %r10
    jmp .loop_j_ab
    
.next_i_ab:
    inc %r9
    jmp .loop_i_ab
    
.after_ab:
    # Update A from B
    mov $1, %r9           # i = 1
.loop_i_ba:
    cmp %r13, %r9
    jge .after_ba
    mov %r13, %rax
    sub $1, %rax
    cmp %r9, %rax
    jle .after_ba
    
    mov $1, %r10          # j = 1
.loop_j_ba:
    cmp %r13, %r10
    jge .next_i_ba
    mov %r13, %rax
    sub $1, %rax
    cmp %r10, %rax
    jle .next_i_ba
    
    mov $1, %r11          # k = 1
.loop_k_ba:
    cmp %r13, %r11
    jge .next_j_ba
    mov %r13, %rax
    sub $1, %rax
    cmp %r11, %rax
    jle .next_j_ba
    
    # Calculate index: (i*n + j)*n + k
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    
    # Load B[i,j,k]
    movsd (%r15,%rax,8), %xmm1
    
    # Compute sum of neighbors (similar to above but from B)
    # Add B[i-1,j,k]
    mov %r9, %rax
    sub $1, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r15,%rax,8), %xmm2
    addsd %xmm2, %xmm1
    
    # Add B[i+1,j,k]
    mov %r9, %rax
    add $1, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r15,%rax,8), %xmm2
    addsd %xmm2, %xmm1
    
    # Subtract 2*B[i,j,k]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r15,%rax,8), %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    
    # Add B[i,j-1,k]
    mov %r9, %rax
    imul %r13, %rax
    mov %r10, %rbx
    sub $1, %rbx
    add %rbx, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r15,%rax,8), %xmm2
    addsd %xmm2, %xmm1
    
    # Add B[i,j+1,k]
    mov %r9, %rax
    imul %r13, %rax
    mov %r10, %rbx
    add $1, %rbx
    add %rbx, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r15,%rax,8), %xmm2
    addsd %xmm2, %xmm1
    
    # Subtract 2*B[i,j,k]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r15,%rax,8), %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    
    # Add B[i,j,k-1]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    mov %r11, %rbx
    sub $1, %rbx
    add %rbx, %rax
    movsd (%r15,%rax,8), %xmm2
    addsd %xmm2, %xmm1
    
    # Add B[i,j,k+1]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    mov %r11, %rbx
    add $1, %rbx
    add %rbx, %rax
    movsd (%r15,%rax,8), %xmm2
    addsd %xmm2, %xmm1
    
    # Subtract 2*B[i,j,k]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r15,%rax,8), %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    
    # Multiply by 0.125
    movsd .LC0(%rip), %xmm2
    mulsd %xmm2, %xmm1
    
    # Add B[i,j,k]
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    movsd (%r15,%rax,8), %xmm2
    addsd %xmm2, %xmm1
    
    # Store in A[i,j,k]
    movsd %xmm1, (%r14,%rax,8)
    
    inc %r11
    jmp .loop_k_ba
    
.next_j_ba:
    inc %r10
    jmp .loop_j_ba
    
.next_i_ba:
    inc %r9
    jmp .loop_i_ba
    
.after_ba:
    inc %r8
    jmp .timestep_loop
    
.done:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC0:
    .double 0.125
