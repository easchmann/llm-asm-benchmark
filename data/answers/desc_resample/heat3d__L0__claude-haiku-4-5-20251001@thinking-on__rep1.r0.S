.globl heat3d

.section .rodata
.align 8
const_0125: .double 0.125

.text

heat3d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save base pointers and n
    mov %rsi, %r12              # r12 = n
    mov %rdx, %r14              # r14 = A base
    mov %rcx, %r15              # r15 = B base
    
    # Compute n*n
    mov %r12, %r13
    imul %r12, %r13             # r13 = n*n
    
    # Precompute byte offsets
    mov %r13, %rax
    imul $8, %rax
    mov %rax, -8(%rbp)          # -8(%rbp) = n*n*8
    
    mov %r12, %rax
    imul $8, %rax
    mov %rax, -16(%rbp)         # -16(%rbp) = n*8
    
    # Precompute base address difference
    mov %r15, %rax
    sub %r14, %rax
    mov %rax, -24(%rbp)         # -24(%rbp) = B_base - A_base
    
    xor %r8, %r8                # r8 = t (timestep counter)
    
.L_tsteps:
    cmp %rdi, %r8
    jge .L_done
    
    # First loop: compute B from A
    mov $1, %r9                 # r9 = i
    lea -1(%r12), %r10          # r10 = n - 1 (loop limit)
    
.L_i1:
    cmp %r10, %r9
    jge .L_i2_start
    
    mov $1, %r11                # r11 = j
    
.L_j1:
    cmp %r10, %r11
    jge .L_i1_inc
    
    mov $1, %rax                # rax = k
    
.L_k1:
    cmp %r10, %rax
    jge .L_j1_inc
    
    # Compute logical index: (i*n + j)*n + k
    mov %r9, %rbx
    imul %r12, %rbx
    add %r11, %rbx
    imul %r12, %rbx
    add %rax, %rbx
    
    # Load offset values
    mov -8(%rbp), %rcx          # rcx = n*n*8
    mov -16(%rbp), %rdx         # rdx = n*8
    
    # Compute byte address of A[i,j,k]
    lea (%r14, %rbx, 8), %rbx
    
    # Load center and neighbor values
    movsd (%rbx), %xmm0         # xmm0 = A[i,j,k]
    movsd -8(%rbx, %rcx), %xmm1  # xmm1 = A[i-1,j,k]
    movsd (%rbx, %rcx), %xmm2    # xmm2 = A[i+1,j,k]
    movsd -8(%rbx, %rdx), %xmm3  # xmm3 = A[i,j-1,k]
    movsd (%rbx, %rdx), %xmm4    # xmm4 = A[i,j+1,k]
    movsd -8(%rbx), %xmm5        # xmm5 = A[i,j,k-1]
    movsd 8(%rbx), %xmm6         # xmm6 = A[i,j,k+1]
    
    # Compute stencil: 0.125*(A[i-1,j,k] + A[i+1,j,k] - 2*A[i,j,k])
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    subsd %xmm7, %xmm1
    mulsd const_0125(%rip), %xmm1
    
    # Compute stencil: 0.125*(A[i,j-1,k] + A[i,j+1,k] - 2*A[i,j,k])
    addsd %xmm4, %xmm3
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    subsd %xmm7, %xmm3
    mulsd const_0125(%rip), %xmm3
    
    # Compute stencil: 0.125*(A[i,j,k-1] + A[i,j,k+1] - 2*A[i,j,k])
    addsd %xmm6, %xmm5
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    subsd %xmm7, %xmm5
    mulsd const_0125(%rip), %xmm5
    
    # Sum all terms: B[i,j,k] = term1 + term2 + term3 + A[i,j,k]
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm0, %xmm1
    
    # Convert from A address to B address
    add -24(%rbp), %rbx
    
    # Store result in B[i,j,k]
    movsd %xmm1, (%rbx)
    
    inc %rax
    jmp .L_k1
    
.L_j1_inc:
    inc %r11
    jmp .L_j1
    
.L_i1_inc:
    inc %r9
    jmp .L_i1
    
.L_i2_start:
    # Second loop: compute A from B
    mov $1, %r9
    
.L_i2:
    cmp %r10, %r9
    jge .L_tsteps_next
    
    mov $1, %r11
    
.L_j2:
    cmp %r10, %r11
    jge .L_i2_inc
    
    mov $1, %rax
    
.L_k2:
    cmp %r10, %rax
    jge .L_j2_inc
    
    # Compute logical index
    mov %r9, %rbx
    imul %r12, %rbx
    add %r11, %rbx
    imul %r12, %rbx
    add %rax, %rbx
    
    # Load offset values
    mov -8(%rbp), %rcx
    mov -16(%rbp), %rdx
    
    # Compute byte address of B[i,j,k]
    lea (%r15, %rbx, 8), %rbx
    
    # Load center and neighbor values
    movsd (%rbx), %xmm0
    movsd -8(%rbx, %rcx), %xmm1
    movsd (%rbx, %rcx), %xmm2
    movsd -8(%rbx, %rdx), %xmm3
    movsd (%rbx, %rdx), %xmm4
    movsd -8(%rbx), %xmm5
    movsd 8(%rbx), %xmm6
    
    # Compute stencil terms
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    subsd %xmm7, %xmm1
    mulsd const_0125(%rip), %xmm1
    
    addsd %xmm4, %xmm3
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    subsd %xmm7, %xmm3
    mulsd const_0125(%rip), %xmm3
    
    addsd %xmm6, %xmm5
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    subsd %xmm7, %xmm5
    mulsd const_0125(%rip), %xmm5
    
    # Sum all terms
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm0, %xmm1
    
    # Convert from B address to A address
    sub -24(%rbp), %rbx
    
    # Store result in A[i,j,k]
    movsd %xmm1, (%rbx)
    
    inc %rax
    jmp .L_k2
    
.L_j2_inc:
    inc %r11
    jmp .L_j2
    
.L_i2_inc:
    inc %r9
    jmp .L_i2
    
.L_tsteps_next:
    inc %r8
    jmp .L_tsteps
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $32, %rsp
    pop %rbp
    ret
