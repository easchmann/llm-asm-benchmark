.globl heat3d
.type heat3d, @function
.section .text

heat3d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    sub $8, %rsp
    
    # Save parameters
    mov %rdi, %r12          # tsteps
    mov %rsi, %rbx          # n
    mov %rdx, %r13          # A
    mov %rcx, %r14          # B
    
    # Compute constants
    mov %rbx, %rax
    imul %rbx, %rax          # n^2
    mov %rax, %r15           # n^2
    
    # Loop over time steps
    xor %rbp, %rbp          # step counter
.time_step_loop:
    cmp %r12, %rbp
    jge .done
    
    # Step 1: B = A + 0.125*(D_i A + D_j A + D_k A)
    # Then copy B to A
    
    # Compute 0.125 in a register
    movsd .L_0_125(%rip), %xmm15
    
    # Loop over i, j, k interior points
    # i from 1 to n-2
    mov $1, %rax
.i_loop_1:
    lea -2(%rbx), %rdx      # n-2
    cmp %rdx, %rax
    jg .end_i_loop_1
    
    # j from 1 to n-2
    mov $1, %rsi
.j_loop_1:
    cmp %rdx, %rsi
    jg .end_j_loop_1
    
    # k from 1 to n-2
    mov $1, %rdi
.k_loop_1:
    cmp %rdx, %rdi
    jg .end_k_loop_1
    
    # Compute index (i,j,k)
    mov %rax, %r9
    imul %rbx, %r9
    add %rsi, %r9
    imul %rbx, %r9
    add %rdi, %r9           # r9 = index
    
    # Load A[i,j,k]
    movsd (%r13,%r9,8), %xmm0
    
    # Compute neighbor indices
    # A[i+1,j,k]
    mov %r9, %r10
    add $1, %r10
    movsd (%r13,%r10,8), %xmm1
    add %r9, %r9            # double index for i-1
    sub $1, %r9
    movsd (%r13,%r9,8), %xmm2
    # D_i: xmm1 - 2*xmm0 + xmm2
    movsd %xmm0, %xmm3
    addsd %xmm0, %xmm3
    subsd %xmm3, %xmm1
    addsd %xmm2, %xmm1      # xmm1 = D_i
    
    # A[i,j+1,k]
    lea (%rax,%rbx,1), %rcx
    imul %rbx, %rcx
    add %rsi, %rcx
    add $1, %rcx
    imul %rbx, %rcx
    add %rdi, %rcx
    movsd (%r13,%rcx,8), %xmm2
    # A[i,j-1,k]
    lea (%rax,%rbx,1), %rcx
    imul %rbx, %rcx
    add %rsi, %rcx
    sub $1, %rcx
    imul %rbx, %rcx
    add %rdi, %rcx
    movsd (%r13,%rcx,8), %xmm3
    # D_j: xmm2 - 2*xmm0 + xmm3
    movsd %xmm0, %xmm4
    addsd %xmm0, %xmm4
    subsd %xmm4, %xmm2
    addsd %xmm3, %xmm2      # xmm2 = D_j
    
    # A[i,j,k+1]
    lea (%rax,%rbx,1), %rcx
    imul %rbx, %rcx
    add %rsi, %rcx
    imul %rbx, %rcx
    add %rdi, %rcx
    add $1, %rcx
    movsd (%r13,%rcx,8), %xmm3
    # A[i,j,k-1]
    lea (%rax,%rbx,1), %rcx
    imul %rbx, %rcx
    add %rsi, %rcx
    imul %rbx, %rcx
    add %rdi, %rcx
    sub $1, %rcx
    movsd (%r13,%rcx,8), %xmm4
    # D_k: xmm3 - 2*xmm0 + xmm4
    movsd %xmm0, %xmm5
    addsd %xmm0, %xmm5
    subsd %xmm5, %xmm3
    addsd %xmm4, %xmm3      # xmm3 = D_k
    
    # Sum D_i + D_j + D_k
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1      # xmm1 = D_i+D_j+D_k
    
    # Multiply by 0.125
    mulsd %xmm15, %xmm1
    
    # B = A + result
    movsd %xmm0, %xmm4
    addsd %xmm1, %xmm4
    movsd %xmm4, (%r14,%r9,8)
    
    # Restore r9 (it was modified)
    # Recompute r9 since we lost it
    mov %rax, %r9
    imul %rbx, %r9
    add %rsi, %r9
    imul %rbx, %r9
    add %rdi, %r9
    
    # Now copy B[i,j,k] to A[i,j,k]
    movsd (%r14,%r9,8), %xmm0
    movsd %xmm0, (%r13,%r9,8)
    
    inc %rdi
    jmp .k_loop_1
.end_k_loop_1:
    inc %rsi
    jmp .j_loop_1
.end_j_loop_1:
    inc %rax
    jmp .i_loop_1
.end_i_loop_1:
    
    inc %rbp
    jmp .time_step_loop
    
.done:
    add $8, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.L_0_125:
    .double 0.125
