.globl heat3d
heat3d:
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Parameters: rdi=tsteps, rsi=n, rdx=A, rcx=B
    mov %rdi, %r12       # r12 = tsteps
    mov %rsi, %r13       # r13 = n
    mov %rdx, %r14       # r14 = A
    mov %rcx, %r15       # r15 = B
    
    # Precompute n*n
    mov %r13, %r11
    imul %r13, %r11      # r11 = n*n
    
    # Boundary check
    test %r12, %r12
    jle .L_end
    test %r13, %r13
    jle .L_end
    cmp $3, %r13
    jl .L_end
    
    lea -1(%r13), %r10   # r10 = n-1 (loop limit)
    
.L_timestep_loop:
    # ===== A -> B step =====
    mov $1, %r8          # r8 = i (start from 1)
.L_ab_i_loop:
    cmp %r10, %r8
    jge .L_ab_i_done
    
    mov %r8, %rax
    imul %r11, %rax      # rax = i*n*n
    
    mov $1, %r9          # r9 = j (start from 1)
.L_ab_j_loop:
    cmp %r10, %r9
    jge .L_ab_j_done
    
    mov %r9, %rbx
    imul %r13, %rbx      # rbx = j*n
    
    mov $1, %rcx         # rcx = k (start from 1)
.L_ab_k_loop:
    cmp %r10, %rcx
    jge .L_ab_k_done
    
    # Calculate offset: i*n*n + j*n + k
    mov %rax, %rsi
    add %rbx, %rsi
    add %rcx, %rsi
    
    # Load center value from A
    movsd (%r14, %rsi, 8), %xmm0  # xmm0 = A[i,j,k]
    
    # Load neighbors from A
    mov %rsi, %rdx
    sub %r11, %rdx
    movsd (%r14, %rdx, 8), %xmm1  # A[i-1,j,k]
    
    mov %rsi, %rdx
    add %r11, %rdx
    movsd (%r14, %rdx, 8), %xmm2  # A[i+1,j,k]
    
    mov %rsi, %rdx
    sub %r13, %rdx
    movsd (%r14, %rdx, 8), %xmm3  # A[i,j-1,k]
    
    mov %rsi, %rdx
    add %r13, %rdx
    movsd (%r14, %rdx, 8), %xmm4  # A[i,j+1,k]
    
    mov %rsi, %rdx
    sub $1, %rdx
    movsd (%r14, %rdx, 8), %xmm5  # A[i,j,k-1]
    
    mov %rsi, %rdx
    add $1, %rdx
    movsd (%r14, %rdx, 8), %xmm6  # A[i,j,k+1]
    
    # Compute Laplacian = sum of neighbors - 6*center
    addsd %xmm2, %xmm1  # xmm1 += A[i+1,j,k]
    addsd %xmm4, %xmm3  # xmm3 += A[i,j+1,k]
    addsd %xmm6, %xmm5  # xmm5 += A[i,j,k+1]
    
    addsd %xmm3, %xmm1  # xmm1 = sum of four neighbors
    addsd %xmm5, %xmm1  # xmm1 = sum of all six neighbors
    
    movsd %xmm0, %xmm2
    mulsd .LC0(%rip), %xmm2  # xmm2 = 6*center
    subsd %xmm2, %xmm1  # xmm1 = Laplacian
    
    # Multiply by 0.125 and add to center
    mulsd .LC1(%rip), %xmm1  # xmm1 *= 0.125
    addsd %xmm0, %xmm1  # xmm1 = center + 0.125*Laplacian
    
    # Store in B[i,j,k]
    movsd %xmm1, (%r15, %rsi, 8)
    
    inc %rcx
    jmp .L_ab_k_loop
    
.L_ab_k_done:
    inc %r9
    jmp .L_ab_j_loop
    
.L_ab_j_done:
    inc %r8
    jmp .L_ab_i_loop
    
.L_ab_i_done:
    # ===== B -> A step =====
    mov $1, %r8
.L_ba_i_loop:
    cmp %r10, %r8
    jge .L_ba_i_done
    
    mov %r8, %rax
    imul %r11, %rax
    
    mov $1, %r9
.L_ba_j_loop:
    cmp %r10, %r9
    jge .L_ba_j_done
    
    mov %r9, %rbx
    imul %r13, %rbx
    
    mov $1, %rcx
.L_ba_k_loop:
    cmp %r10, %rcx
    jge .L_ba_k_done
    
    mov %rax, %rsi
    add %rbx, %rsi
    add %rcx, %rsi
    
    movsd (%r15, %rsi, 8), %xmm0
    
    mov %rsi, %rdx
    sub %r11, %rdx
    movsd (%r15, %rdx, 8), %xmm1
    
    mov %rsi, %rdx
    add %r11, %rdx
    movsd (%r15, %rdx, 8), %xmm2
    
    mov %rsi, %rdx
    sub %r13, %rdx
    movsd (%r15, %rdx, 8), %xmm3
    
    mov %rsi, %rdx
    add %r13, %rdx
    movsd (%r15, %rdx, 8), %xmm4
    
    mov %rsi, %rdx
    sub $1, %rdx
    movsd (%r15, %rdx, 8), %xmm5
    
    mov %rsi, %rdx
    add $1, %rdx
    movsd (%r15, %rdx, 8), %xmm6
    
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    movsd %xmm0, %xmm2
    mulsd .LC0(%rip), %xmm2
    subsd %xmm2, %xmm1
    
    mulsd .LC1(%rip), %xmm1
    addsd %xmm0, %xmm1
    
    movsd %xmm1, (%r14, %rsi, 8)
    
    inc %rcx
    jmp .L_ba_k_loop
    
.L_ba_k_done:
    inc %r9
    jmp .L_ba_j_loop
    
.L_ba_j_done:
    inc %r8
    jmp .L_ba_i_loop
    
.L_ba_i_done:
    
    dec %r12
    jnz .L_timestep_loop
    
.L_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.align 8
.LC0:
    .double 6.0
.align 8
.LC1:
    .double 0.125
