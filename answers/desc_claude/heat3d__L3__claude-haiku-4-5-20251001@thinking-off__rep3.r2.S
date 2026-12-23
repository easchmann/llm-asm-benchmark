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
    sub $8, %rsp
    
    # Save arguments
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %r15        # r15 = B
    
    # Check if tsteps <= 0
    cmp $0, %r12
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
    
    # Load center value
    movsd (%r14,%rbx,8), %xmm0  # xmm0 = A[i,j,k]
    
    # Calculate n*n for i-direction offset
    mov %r13, %rcx
    imul %r13, %rcx       # rcx = n*n
    
    # Load neighbors and accumulate
    movsd (%r14,%rbx,8), %xmm1   # Start with 0, will add all neighbors
    xorpd %xmm1, %xmm1
    
    # Add A[i-1,j,k]
    mov %rbx, %rdx
    sub %rcx, %rdx
    addsd (%r14,%rdx,8), %xmm1
    
    # Add A[i+1,j,k]
    mov %rbx, %rdx
    add %rcx, %rdx
    addsd (%r14,%rdx,8), %xmm1
    
    # Add A[i,j-1,k]
    mov %rbx, %rdx
    sub %r13, %rdx
    addsd (%r14,%rdx,8), %xmm1
    
    # Add A[i,j+1,k]
    mov %rbx, %rdx
    add %r13, %rdx
    addsd (%r14,%rdx,8), %xmm1
    
    # Add A[i,j,k-1]
    mov %rbx, %rdx
    sub $1, %rdx
    addsd (%r14,%rdx,8), %xmm1
    
    # Add A[i,j,k+1]
    mov %rbx, %rdx
    add $1, %rdx
    addsd (%r14,%rdx,8), %xmm1
    
    # xmm1 now contains sum of 6 neighbors
    # Compute: sum_neighbors - 6*center
    movsd %xmm0, %xmm2
    mulsd .LC6(%rip), %xmm2      # xmm2 = 6 * center
    subsd %xmm2, %xmm1           # xmm1 = sum_neighbors - 6*center
    
    # Multiply by 0.125
    mulsd .LC0(%rip), %xmm1      # xmm1 *= 0.125
    
    # Add original center value
    addsd %xmm0, %xmm1           # xmm1 = A[i,j,k] + 0.125 * laplacian
    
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
    
    # Load center value
    movsd (%r15,%rbx,8), %xmm0  # xmm0 = B[i,j,k]
    
    # Calculate n*n for i-direction offset
    mov %r13, %rcx
    imul %r13, %rcx       # rcx = n*n
    
    # Load neighbors and accumulate
    xorpd %xmm1, %xmm1
    
    # Add B[i-1,j,k]
    mov %rbx, %rdx
    sub %rcx, %rdx
    addsd (%r15,%rdx,8), %xmm1
    
    # Add B[i+1,j,k]
    mov %rbx, %rdx
    add %rcx, %rdx
    addsd (%r15,%rdx,8), %xmm1
    
    # Add B[i,j-1,k]
    mov %rbx, %rdx
    sub %r13, %rdx
    addsd (%r15,%rdx,8), %xmm1
    
    # Add B[i,j+1,k]
    mov %rbx, %rdx
    add %r13, %rdx
    addsd (%r15,%rdx,8), %xmm1
    
    # Add B[i,j,k-1]
    mov %rbx, %rdx
    sub $1, %rdx
    addsd (%r15,%rdx,8), %xmm1
    
    # Add B[i,j,k+1]
    mov %rbx, %rdx
    add $1, %rdx
    addsd (%r15,%rdx,8), %xmm1
    
    # xmm1 now contains sum of 6 neighbors
    # Compute: sum_neighbors - 6*center
    movsd %xmm0, %xmm2
    mulsd .LC6(%rip), %xmm2      # xmm2 = 6 * center
    subsd %xmm2, %xmm1           # xmm1 = sum_neighbors - 6*center
    
    # Multiply by 0.125
    mulsd .LC0(%rip), %xmm1      # xmm1 *= 0.125
    
    # Add original center value
    addsd %xmm0, %xmm1           # xmm1 = B[i,j,k] + 0.125 * laplacian
    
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
    add $8, %rsp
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
.LC6:
    .double 6.0
