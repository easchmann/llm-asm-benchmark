.globl heat3d

heat3d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save parameters
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %r15        # r15 = B
    
    # Setup constants
    movsd .LC0(%rip), %xmm14      # xmm14 = 2.0
    movsd .LC1(%rip), %xmm15      # xmm15 = 0.125
    
    # Main time step loop
    xor %r8, %r8          # r8 = time step counter
    
.time_loop:
    cmp %r12, %r8
    jge .time_loop_end
    
    # Update B from A (first half of time step)
    mov $1, %r9           # i loop
.i_loop_1:
    cmp %r13, %r9
    jge .i_loop_1_end
    
    mov $1, %r10          # j loop
.j_loop_1:
    cmp %r13, %r10
    jge .j_loop_1_end
    
    mov $1, %r11          # k loop
.k_loop_1:
    cmp %r13, %r11
    jge .k_loop_1_end
    
    # Calculate index for (i,j,k): i*n*n + j*n + k
    mov %r9, %rax
    imul %r13, %rax       # rax = i*n
    add %r10, %rax        # rax = i*n + j
    imul %r13, %rax       # rax = (i*n + j)*n
    add %r11, %rax        # rax = (i*n + j)*n + k
    
    # Load A[i,j,k]
    movsd (%r14,%rax,8), %xmm0
    
    # Calculate index for (i-1,j,k)
    mov %r9, %rbx
    dec %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r14,%rbx,8), %xmm1
    
    # Calculate index for (i+1,j,k)
    mov %r9, %rbx
    inc %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r14,%rbx,8), %xmm2
    
    # i-direction: A[i-1,j,k] + A[i+1,j,k] - 2*A[i,j,k]
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm14, %xmm2
    subsd %xmm2, %xmm1
    
    # Calculate index for (i,j-1,k)
    mov %r9, %rbx
    imul %r13, %rbx
    mov %r10, %rcx
    dec %rcx
    add %rcx, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r14,%rbx,8), %xmm3
    
    # Calculate index for (i,j+1,k)
    mov %r9, %rbx
    imul %r13, %rbx
    mov %r10, %rcx
    inc %rcx
    add %rcx, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r14,%rbx,8), %xmm4
    
    # j-direction: A[i,j-1,k] + A[i,j+1,k] - 2*A[i,j,k]
    addsd %xmm4, %xmm3
    movsd %xmm0, %xmm4
    mulsd %xmm14, %xmm4
    subsd %xmm4, %xmm3
    
    # Calculate index for (i,j,k-1)
    mov %r9, %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    mov %r11, %rcx
    dec %rcx
    add %rcx, %rbx
    movsd (%r14,%rbx,8), %xmm5
    
    # Calculate index for (i,j,k+1)
    mov %r9, %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    mov %r11, %rcx
    inc %rcx
    add %rcx, %rbx
    movsd (%r14,%rbx,8), %xmm6
    
    # k-direction: A[i,j,k-1] + A[i,j,k+1] - 2*A[i,j,k]
    addsd %xmm6, %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm14, %xmm6
    subsd %xmm6, %xmm5
    
    # Sum all three directions
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    # Multiply by 0.125
    mulsd %xmm15, %xmm1
    
    # Add to A[i,j,k] to get B[i,j,k]
    addsd %xmm0, %xmm1
    
    # Store in B[i,j,k]
    movsd %xmm1, (%r15,%rax,8)
    
    inc %r11
    jmp .k_loop_1
    
.k_loop_1_end:
    inc %r10
    jmp .j_loop_1
    
.j_loop_1_end:
    inc %r9
    jmp .i_loop_1
    
.i_loop_1_end:
    
    # Update A from B (second half of time step)
    mov $1, %r9           # i loop
.i_loop_2:
    cmp %r13, %r9
    jge .i_loop_2_end
    
    mov $1, %r10          # j loop
.j_loop_2:
    cmp %r13, %r10
    jge .j_loop_2_end
    
    mov $1, %r11          # k loop
.k_loop_2:
    cmp %r13, %r11
    jge .k_loop_2_end
    
    # Calculate index for (i,j,k)
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    
    # Load B[i,j,k]
    movsd (%r15,%rax,8), %xmm0
    
    # Calculate index for (i-1,j,k)
    mov %r9, %rbx
    dec %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r15,%rbx,8), %xmm1
    
    # Calculate index for (i+1,j,k)
    mov %r9, %rbx
    inc %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r15,%rbx,8), %xmm2
    
    # i-direction: B[i-1,j,k] + B[i+1,j,k] - 2*B[i,j,k]
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm14, %xmm2
    subsd %xmm2, %xmm1
    
    # Calculate index for (i,j-1,k)
    mov %r9, %rbx
    imul %r13, %rbx
    mov %r10, %rcx
    dec %rcx
    add %rcx, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r15,%rbx,8), %xmm3
    
    # Calculate index for (i,j+1,k)
    mov %r9, %rbx
    imul %r13, %rbx
    mov %r10, %rcx
    inc %rcx
    add %rcx, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r15,%rbx,8), %xmm4
    
    # j-direction: B[i,j-1,k] + B[i,j+1,k] - 2*B[i,j,k]
    addsd %xmm4, %xmm3
    movsd %xmm0, %xmm4
    mulsd %xmm14, %xmm4
    subsd %xmm4, %xmm3
    
    # Calculate index for (i,j,k-1)
    mov %r9, %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    mov %r11, %rcx
    dec %rcx
    add %rcx, %rbx
    movsd (%r15,%rbx,8), %xmm5
    
    # Calculate index for (i,j,k+1)
    mov %r9, %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    mov %r11, %rcx
    inc %rcx
    add %rcx, %rbx
    movsd (%r15,%rbx,8), %xmm6
    
    # k-direction: B[i,j,k-1] + B[i,j,k+1] - 2*B[i,j,k]
    addsd %xmm6, %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm14, %xmm6
    subsd %xmm6, %xmm5
    
    # Sum all three directions
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    # Multiply by 0.125
    mulsd %xmm15, %xmm1
    
    # Add to B[i,j,k] to get A[i,j,k]
    addsd %xmm0, %xmm1
    
    # Store in A[i,j,k]
    movsd %xmm1, (%r14,%rax,8)
    
    inc %r11
    jmp .k_loop_2
    
.k_loop_2_end:
    inc %r10
    jmp .j_loop_2
    
.j_loop_2_end:
    inc %r9
    jmp .i_loop_2
    
.i_loop_2_end:
    
    inc %r8
    jmp .time_loop
    
.time_loop_end:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

.LC0:
    .double 2.0
.LC1:
    .double 0.125
