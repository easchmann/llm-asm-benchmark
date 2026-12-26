.globl heat3d

heat3d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Allocate space for temporaries
    sub $32, %rsp
    
    # Save parameters
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %r15        # r15 = B
    
    # Calculate n^2 for later use
    mov %r13, %rax
    imul %r13, %rax       # rax = n*n
    mov %rax, -8(%rbp)    # store n^2
    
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
    
    # Calculate indices
    # Current: (i,j,k) -> (i*n + j)*n + k
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    
    # Load A[i,j,k]
    movsd (%r14,%rax,8), %xmm0
    
    # Load A[i-1,j,k]
    mov %r9, %rbx
    dec %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r14,%rbx,8), %xmm1
    
    # Load A[i+1,j,k]
    mov %r9, %rbx
    inc %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r14,%rbx,8), %xmm2
    
    # Load A[i,j-1,k]
    mov %r9, %rbx
    imul %r13, %rbx
    mov %r10, %rcx
    dec %rcx
    add %rcx, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r14,%rbx,8), %xmm3
    
    # Load A[i,j+1,k]
    mov %r9, %rbx
    imul %r13, %rbx
    mov %r10, %rcx
    inc %rcx
    add %rcx, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r14,%rbx,8), %xmm4
    
    # Load A[i,j,k-1]
    mov %r9, %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    mov %r11, %rcx
    dec %rcx
    add %rcx, %rbx
    movsd (%r14,%rbx,8), %xmm5
    
    # Load A[i,j,k+1]
    mov %r9, %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    mov %r11, %rcx
    inc %rcx
    add %rcx, %rbx
    movsd (%r14,%rbx,8), %xmm6
    
    # Compute differences
    # xmm1 + xmm2 - 2*xmm0 (i direction)
    addsd %xmm2, %xmm1
    mov $2.0, %rax
    cvtsi2sd %rax, %xmm7
    mulsd %xmm7, %xmm0
    subsd %xmm0, %xmm1
    
    # xmm3 + xmm4 - 2*A[i,j,k] (j direction)
    movsd (%r14,%r9,%r13,8), %xmm0
    imul %r13, %r9
    add %r10, %r9
    imul %r13, %r9
    add %r11, %r9
    movsd (%r14,%r9,8), %xmm0
    addsd %xmm4, %xmm3
    mulsd %xmm7, %xmm0
    subsd %xmm0, %xmm3
    
    # xmm5 + xmm6 - 2*A[i,j,k] (k direction)
    movsd (%r14,%r9,8), %xmm0
    addsd %xmm6, %xmm5
    mulsd %xmm7, %xmm0
    subsd %xmm0, %xmm5
    
    # Sum differences
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    # Multiply by 0.125
    mov $0x3fc0000000000000, %rax  # 0.125 in IEEE 754
    movq %rax, %xmm0
    mulsd %xmm0, %xmm1
    
    # Add to A[i,j,k]
    movsd (%r14,%r9,8), %xmm0
    addsd %xmm0, %xmm1
    
    # Store in B[i,j,k]
    movsd %xmm1, (%r15,%r9,8)
    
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
    
    # Calculate indices and perform similar computation
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    
    movsd (%r15,%rax,8), %xmm0
    
    mov %r9, %rbx
    dec %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r15,%rbx,8), %xmm1
    
    mov %r9, %rbx
    inc %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r15,%rbx,8), %xmm2
    
    addsd %xmm2, %xmm1
    mov $2.0, %rbx
    cvtsi2sd %rbx, %xmm7
    movsd %xmm0, %xmm2
    mulsd %xmm7, %xmm2
    subsd %xmm2, %xmm1
    
    mov %r9, %rbx
    imul %r13, %rbx
    mov %r10, %rcx
    dec %rcx
    add %rcx, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r15,%rbx,8), %xmm3
    
    mov %r9, %rbx
    imul %r13, %rbx
    mov %r10, %rcx
    inc %rcx
    add %rcx, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r15,%rbx,8), %xmm4
    
    addsd %xmm4, %xmm3
    movsd %xmm0, %xmm4
    mulsd %xmm7, %xmm4
    subsd %xmm4, %xmm3
    
    addsd %xmm3, %xmm1
    
    mov %r9, %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    mov %r11, %rcx
    dec %rcx
    add %rcx, %rbx
    movsd (%r15,%rbx,8), %xmm5
    
    mov %r9, %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    mov %r11, %rcx
    inc %rcx
    add %rcx, %rbx
    movsd (%r15,%rbx,8), %xmm6
    
    addsd %xmm6, %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm7, %xmm6
    subsd %xmm6, %xmm5
    
    addsd %xmm5, %xmm1
    
    mov $0x3fc0000000000000, %rbx
    movq %rbx, %xmm0
    mulsd %xmm0, %xmm1
    
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    
    movsd (%r15,%rax,8), %xmm0
    addsd %xmm0, %xmm1
    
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
    
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
