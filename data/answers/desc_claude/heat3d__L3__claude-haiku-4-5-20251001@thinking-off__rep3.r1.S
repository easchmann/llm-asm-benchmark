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
    sub $16, %rsp
    
    # Save arguments
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %r15        # r15 = B
    
    # Check if tsteps <= 0
    test %r12, %r12
    jle .done
    
    xor %r8, %r8          # r8 = current timestep counter
    
.timestep_loop:
    cmp %r8, %r12
    jle .done
    
    # Update B from A
    mov $1, %r9           # i = 1
.loop_i_ab:
    mov %r13, %rax
    sub $1, %rax          # rax = n - 1
    cmp %r9, %rax
    jle .after_ab
    
    mov $1, %r10          # j = 1
.loop_j_ab:
    cmp %r10, %rax
    jle .next_i_ab
    
    mov $1, %r11          # k = 1
.loop_k_ab:
    cmp %r11, %rax
    jle .next_j_ab
    
    # Calculate index: (i*n + j)*n + k
    mov %r9, %rbx
    imul %r13, %rbx       # i*n
    add %r10, %rbx        # i*n + j
    imul %r13, %rbx       # (i*n + j)*n
    add %r11, %rbx        # (i*n + j)*n + k
    
    # Start with center value
    movsd (%r14,%rbx,8), %xmm0  # xmm0 = A[i,j,k]
    
    # Compute sum of 6 neighbors
    movsd %xmm0, %xmm1
    movsd %xmm1, %xmm2
    movsd %xmm1, %xmm3
    movsd %xmm1, %xmm4
    movsd %xmm1, %xmm5
    movsd %xmm1, %xmm6
    
    # Add A[i-1,j,k]
    mov %rbx, %rcx
    mov %r13, %rdx
    imul %rdx, %rdx       # rdx = n*n
    sub %rdx, %rcx
    addsd (%r14,%rcx,8), %xmm1
    
    # Add A[i+1,j,k]
    mov %rbx, %rcx
    add %rdx, %rcx
    addsd (%r14,%rcx,8), %xmm2
    
    # Add A[i,j-1,k]
    mov %rbx, %rcx
    sub %r13, %rcx
    addsd (%r14,%rcx,8), %xmm3
    
    # Add A[i,j+1,k]
    mov %rbx, %rcx
    add %r13, %rcx
    addsd (%r14,%rcx,8), %xmm4
    
    # Add A[i,j,k-1]
    mov %rbx, %rcx
    dec %rcx
    addsd (%r14,%rcx,8), %xmm5
    
    # Add A[i,j,k+1]
    mov %rbx, %rcx
    inc %rcx
    addsd (%r14,%rcx,8), %xmm6
    
    # Sum all neighbors
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1    # xmm1 = sum of 6 neighbors
    
    # Multiply center by 6 and subtract
    movsd %xmm0, %xmm2
    addsd %xmm2, %xmm2
    addsd %xmm2, %xmm2
    addsd %xmm2, %xmm2    # xmm2 = 6 * A[i,j,k]
    subsd %xmm2, %xmm1    # xmm1 = sum_neighbors - 6*center
    
    # Multiply by 0.125
    movsd .LC0(%rip), %xmm2
    mulsd %xmm2, %xmm1
    
    # Add original center value
    addsd %xmm0, %xmm1
    
    # Store in B[i,j,k]
    movsd %xmm1, (%r15,%rbx,8)
    
    inc %r11
    jmp .loop_k_ab
    
.next_j_ab:
    inc %r10
    jmp .loop_j_ab
    
.next_i_ab:
    inc %r9
    jmp .loop_i_ab
    
.after_ab:
    # Update A from B (symmetric operation)
    mov $1, %r9           # i = 1
.loop_i_ba:
    mov %r13, %rax
    sub $1, %rax          # rax = n - 1
    cmp %r9, %rax
    jle .after_ba
    
    mov $1, %r10          # j = 1
.loop_j_ba:
    cmp %r10, %rax
    jle .next_i_ba
    
    mov $1, %r11          # k = 1
.loop_k_ba:
    cmp %r11, %rax
    jle .next_j_ba
    
    # Calculate index: (i*n + j)*n + k
    mov %r9, %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    
    # Start with center value
    movsd (%r15,%rbx,8), %xmm0  # xmm0 = B[i,j,k]
    
    # Compute sum of 6 neighbors
    movsd %xmm0, %xmm1
    movsd %xmm1, %xmm2
    movsd %xmm1, %xmm3
    movsd %xmm1, %xmm4
    movsd %xmm1, %xmm5
    movsd %xmm1, %xmm6
    
    # Add B[i-1,j,k]
    mov %rbx, %rcx
    mov %r13, %rdx
    imul %rdx, %rdx       # rdx = n*n
    sub %rdx, %rcx
    addsd (%r15,%rcx,8), %xmm1
    
    # Add B[i+1,j,k]
    mov %rbx, %rcx
    add %rdx, %rcx
    addsd (%r15,%rcx,8), %xmm2
    
    # Add B[i,j-1,k]
    mov %rbx, %rcx
    sub %r13, %rcx
    addsd (%r15,%rcx,8), %xmm3
    
    # Add B[i,j+1,k]
    mov %rbx, %rcx
    add %r13, %rcx
    addsd (%r15,%rcx,8), %xmm4
    
    # Add B[i,j,k-1]
    mov %rbx, %rcx
    dec %rcx
    addsd (%r15,%rcx,8), %xmm5
    
    # Add B[i,j,k+1]
    mov %rbx, %rcx
    inc %rcx
    addsd (%r15,%rcx,8), %xmm6
    
    # Sum all neighbors
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    # Multiply center by 6 and subtract
    movsd %xmm0, %xmm2
    addsd %xmm2, %xmm2
    addsd %xmm2, %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    
    # Multiply by 0.125
    movsd .LC0(%rip), %xmm2
    mulsd %xmm2, %xmm1
    
    # Add original center value
    addsd %xmm0, %xmm1
    
    # Store in A[i,j,k]
    movsd %xmm1, (%r14,%rbx,8)
    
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
    add $16, %rsp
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
