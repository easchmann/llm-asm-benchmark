.globl heat3d
heat3d:
    # Arguments: %rdi=tsteps, %rsi=n, %rdx=A, %rcx=B
    # Precompute constants
    mov %rsi, %r9              # r9 = n
    mov %rsi, %r8
    imul %r8, %r8              # r8 = n*n
    
    lea -2(%rsi), %r10         # r10 = n-2 (loop bound)
    
    test %rdi, %rdi
    jz .done
    
.tstep_loop:
    # First pass: update B from A
    mov $1, %r11               # i = 1
.loop_i_ab:
    cmp %r10, %r11
    jg .i_ab_done
    
    mov $1, %r12               # j = 1
.loop_j_ab:
    cmp %r10, %r12
    jg .j_ab_done
    
    # Compute base index: i*n^2 + j*n
    mov %r11, %rax
    imul %r8, %rax             # rax = i*n^2
    mov %r12, %rbx
    imul %r9, %rbx             # rbx = j*n
    add %rbx, %rax             # rax = i*n^2 + j*n
    
    mov $1, %r13               # k = 1
.loop_k_ab:
    cmp %r10, %r13
    jg .k_ab_done
    
    # Current index: (i*n^2 + j*n + k)
    lea (%rax,%r13), %rbx
    
    # Load A[i,j,k]
    movsd (%rdx,%rbx,8), %xmm0
    
    # Load neighbors
    mov %rbx, %r14
    sub $1, %r14
    movsd (%rdx,%r14,8), %xmm1   # A[i,j,k-1]
    
    mov %rbx, %r14
    add $1, %r14
    movsd (%rdx,%r14,8), %xmm2   # A[i,j,k+1]
    
    mov %rbx, %r14
    sub %r9, %r14
    movsd (%rdx,%r14,8), %xmm3   # A[i,j-1,k]
    
    mov %rbx, %r14
    add %r9, %r14
    movsd (%rdx,%r14,8), %xmm4   # A[i,j+1,k]
    
    mov %rbx, %r14
    sub %r8, %r14
    movsd (%rdx,%r14,8), %xmm5   # A[i-1,j,k]
    
    mov %rbx, %r14
    add %r8, %r14
    movsd (%rdx,%r14,8), %xmm6   # A[i+1,j,k]
    
    # Sum neighbors
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1          # xmm1 = sum of neighbors
    
    # B[i,j,k] = A[i,j,k] + 0.125 * (sum_neighbors - 6*A[i,j,k])
    movsd .six(%rip), %xmm2
    movsd %xmm0, %xmm3
    mulsd %xmm2, %xmm3          # xmm3 = 6*A[i,j,k]
    subsd %xmm3, %xmm1          # xmm1 = sum - 6*A
    
    movsd .oneeighth(%rip), %xmm2
    mulsd %xmm2, %xmm1          # xmm1 = 0.125 * (...)
    addsd %xmm1, %xmm0          # xmm0 = A + 0.125*(...)
    
    movsd %xmm0, (%rcx,%rbx,8)  # Store B[i,j,k]
    
    inc %r13
    jmp .loop_k_ab
    
.k_ab_done:
    inc %r12
    jmp .loop_j_ab
    
.j_ab_done:
    inc %r11
    jmp .loop_i_ab
    
.i_ab_done:
    # Second pass: update A from B
    mov $1, %r11
.loop_i_ba:
    cmp %r10, %r11
    jg .i_ba_done
    
    mov $1, %r12
.loop_j_ba:
    cmp %r10, %r12
    jg .j_ba_done
    
    mov %r11, %rax
    imul %r8, %rax
    mov %r12, %rbx
    imul %r9, %rbx
    add %rbx, %rax
    
    mov $1, %r13
.loop_k_ba:
    cmp %r10, %r13
    jg .k_ba_done
    
    lea (%rax,%r13), %rbx
    
    movsd (%rcx,%rbx,8), %xmm0
    
    mov %rbx, %r14
    sub $1, %r14
    movsd (%rcx,%r14,8), %xmm1
    
    mov %rbx, %r14
    add $1, %r14
    movsd (%rcx,%r14,8), %xmm2
    
    mov %rbx, %r14
    sub %r9, %r14
    movsd (%rcx,%r14,8), %xmm3
    
    mov %rbx, %r14
    add %r9, %r14
    movsd (%rcx,%r14,8), %xmm4
    
    mov %rbx, %r14
    sub %r8, %r14
    movsd (%rcx,%r14,8), %xmm5
    
    mov %rbx, %r14
    add %r8, %r14
    movsd (%rcx,%r14,8), %xmm6
    
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    movsd .six(%rip), %xmm2
    movsd %xmm0, %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    
    movsd .oneeighth(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd %xmm0, (%rdx,%rbx,8)
    
    inc %r13
    jmp .loop_k_ba
    
.k_ba_done:
    inc %r12
    jmp .loop_j_ba
    
.j_ba_done:
    inc %r11
    jmp .loop_i_ba
    
.i_ba_done:
    dec %rdi
    jnz .tstep_loop
    
.done:
    ret

.section .rodata
.align 8
.six:
    .double 6.0
.oneeighth:
    .double 0.125
