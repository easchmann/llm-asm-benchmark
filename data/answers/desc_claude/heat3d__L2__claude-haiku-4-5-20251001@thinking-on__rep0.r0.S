.globl heat3d
heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # r12 = tsteps
    mov %rsi, %r13          # r13 = n
    mov %rdx, %r14          # r14 = A
    mov %rcx, %r15          # r15 = B
    
    mov %r13, %r8
    sub $2, %r8             # r8 = n-2 (loop bound)
    
    mov %r13, %r9
    imul %r13, %r9          # r9 = n*n
    
    mov %r13, %r10          # r10 = n
    
    xor %r11, %r11          # r11 = step counter
    
.step_loop:
    cmp %r12, %r11
    jge .done
    
    # First half: compute B from A
    mov %r14, %rbx          # source = A
    mov %r15, %rcx          # dest = B
    
    mov $1, %rax            # i = 1
.i1:
    cmp %r8, %rax
    jg .second_half
    mov $1, %rdx            # j = 1
.j1:
    cmp %r8, %rdx
    jg .i1_next
    mov $1, %rsi            # k = 1
.k1:
    cmp %r8, %rsi
    jg .j1_next
    
    # Calculate index: i*n^2 + j*n + k
    mov %rax, %r20
    imul %r9, %r20
    mov %rdx, %r21
    imul %r10, %r21
    add %r21, %r20
    add %rsi, %r20          # r20 = center index
    
    # Load center value
    movsd (%rbx,%r20,8), %xmm0
    
    # D_i = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    mov %r20, %r21
    add %r9, %r21
    movsd (%rbx,%r21,8), %xmm1
    mov %r20, %r21
    sub %r9, %r21
    movsd (%rbx,%r21,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm0, %xmm7
    mulsd .const_2(%rip), %xmm7
    subsd %xmm7, %xmm2
    
    # D_j = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    mov %r20, %r21
    add %r10, %r21
    movsd (%rbx,%r21,8), %xmm1
    mov %r20, %r21
    sub %r10, %r21
    movsd (%rbx,%r21,8), %xmm3
    addsd %xmm1, %xmm3
    movsd %xmm0, %xmm7
    mulsd .const_2(%rip), %xmm7
    subsd %xmm7, %xmm3
    
    # D_k = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    mov %r20, %r21
    add $1, %r21
    movsd (%rbx,%r21,8), %xmm1
    mov %r20, %r21
    sub $1, %r21
    movsd (%rbx,%r21,8), %xmm4
    addsd %xmm1, %xmm4
    movsd %xmm0, %xmm7
    mulsd .const_2(%rip), %xmm7
    subsd %xmm7, %xmm4
    
    # Laplacian = D_i + D_j + D_k
    addsd %xmm2, %xmm3
    addsd %xmm4, %xmm3
    
    # B[i,j,k] = A[i,j,k] + 0.125 * Laplacian
    mulsd .const_0125(%rip), %xmm3
    addsd %xmm0, %xmm3
    movsd %xmm3, (%rcx,%r20,8)
    
    inc %rsi
    jmp .k1
.j1_next:
    inc %rdx
    jmp .j1
.i1_next:
    inc %rax
    jmp .i1
    
.second_half:
    # Second half: compute A from B
    mov %r15, %rbx          # source = B
    mov %r14, %rcx          # dest = A
    
    mov $1, %rax            # i = 1
.i2:
    cmp %r8, %rax
    jg .next_step
    mov $1, %rdx            # j = 1
.j2:
    cmp %r8, %rdx
    jg .i2_next
    mov $1, %rsi            # k = 1
.k2:
    cmp %r8, %rsi
    jg .j2_next
    
    # Calculate index: i*n^2 + j*n + k
    mov %rax, %r20
    imul %r9, %r20
    mov %rdx, %r21
    imul %r10, %r21
    add %r21, %r20
    add %rsi, %r20
    
    # Load center value
    movsd (%rbx,%r20,8), %xmm0
    
    # D_i
    mov %r20, %r21
    add %r9, %r21
    movsd (%rbx,%r21,8), %xmm1
    mov %r20, %r21
    sub %r9, %r21
    movsd (%rbx,%r21,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm0, %xmm7
    mulsd .const_2(%rip), %xmm7
    subsd %xmm7, %xmm2
    
    # D_j
    mov %r20, %r21
    add %r10, %r21
    movsd (%rbx,%r21,8), %xmm1
    mov %r20, %r21
    sub %r10, %r21
    movsd (%rbx,%r21,8), %xmm3
    addsd %xmm1, %xmm3
    movsd %xmm0, %xmm7
    mulsd .const_2(%rip), %xmm7
    subsd %xmm7, %xmm3
    
    # D_k
    mov %r20, %r21
    add $1, %r21
    movsd (%rbx,%r21,8), %xmm1
    mov %r20, %r21
    sub $1, %r21
    movsd (%rbx,%r21,8), %xmm4
    addsd %xmm1, %xmm4
    movsd %xmm0, %xmm7
    mulsd .const_2(%rip), %xmm7
    subsd %xmm7, %xmm4
    
    # Laplacian
    addsd %xmm2, %xmm3
    addsd %xmm4, %xmm3
    
    # A[i,j,k] = B[i,j,k] + 0.125 * Laplacian
    mulsd .const_0125(%rip), %xmm3
    addsd %xmm0, %xmm3
    movsd %xmm3, (%rcx,%r20,8)
    
    inc %rsi
    jmp .k2
.j2_next:
    inc %rdx
    jmp .j2
.i2_next:
    inc %rax
    jmp .i2
    
.next_step:
    inc %r11
    jmp .step_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.rodata
.const_2:
    .double 2.0
.const_0125:
    .double 0.125
