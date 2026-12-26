.globl heat3d
.section .text
heat3d:
    # Arguments:
    # rdi = tsteps (number of time steps)
    # rsi = n (dimension size)
    # rdx = A (pointer to A array)
    # rcx = B (pointer to B array)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12    # r12 = tsteps
    mov %rsi, %r13    # r13 = n
    mov %rdx, %r14    # r14 = A
    mov %rcx, %r15    # r15 = B
    
    # Check if n < 3 or tsteps < 1
    cmp $3, %r13
    jl .done
    cmp $1, %r12
    jl .done
    
    xor %r10, %r10    # r10 = step counter
    
.step_loop:
    cmp %r12, %r10
    jge .done
    
    # Compute n*n for array indexing
    mov %r13, %rax
    imul %r13, %rax   # rax = n*n
    
    # Iterate over interior points: 1 <= i,j,k <= n-2
    mov $1, %r8       # i = 1
    
.i_loop:
    mov %r13, %rax
    sub $2, %rax
    cmp %rax, %r8
    jg .next_step
    
    mov $1, %r9       # j = 1
    
.j_loop:
    mov %r13, %rax
    sub $2, %rax
    cmp %rax, %r9
    jg .next_i
    
    mov $1, %r11      # k = 1
    
.k_loop:
    mov %r13, %rax
    sub $2, %rax
    cmp %rax, %r11
    jg .next_j
    
    # Calculate index for (i, j, k): (i*n + j)*n + k
    mov %r8, %rax
    imul %r13, %rax   # rax = i*n
    add %r9, %rax     # rax = i*n + j
    imul %r13, %rax   # rax = (i*n + j)*n
    add %r11, %rax    # rax = (i*n + j)*n + k
    
    # Load A[i,j,k]
    mov (%r14,%rax,8), %xmm0
    
    # Calculate D_i A = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    # Calculate i+1 offset
    mov %r8, %rbx
    inc %rbx
    imul %r13, %rbx
    add %r9, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    mov (%r14,%rbx,8), %xmm1  # A[i+1,j,k]
    
    # Calculate i-1 offset
    mov %r8, %rbx
    dec %rbx
    imul %r13, %rbx
    add %r9, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    mov (%r14,%rbx,8), %xmm2  # A[i-1,j,k]
    
    # D_i A = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    movsd %xmm0, %xmm3
    addsd %xmm2, %xmm3
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm1
    addsd %xmm3, %xmm1  # xmm1 = D_i A
    
    # Calculate D_j A = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    # j+1 offset
    mov %r8, %rbx
    imul %r13, %rbx
    mov %r9, %rax
    inc %rax
    add %rax, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    mov (%r14,%rbx,8), %xmm2  # A[i,j+1,k]
    
    # j-1 offset
    mov %r8, %rbx
    imul %r13, %rbx
    mov %r9, %rax
    dec %rax
    add %rax, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    mov (%r14,%rbx,8), %xmm3  # A[i,j-1,k]
    
    # D_j A
    movsd %xmm0, %xmm4
    addsd %xmm3, %xmm4
    subsd %xmm0, %xmm2
    subsd %xmm0, %xmm2
    addsd %xmm4, %xmm2  # xmm2 = D_j A
    
    # Calculate D_k A = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    # k+1 offset
    mov %r8, %rbx
    imul %r13, %rbx
    add %r9, %rbx
    imul %r13, %rbx
    mov %r11, %rax
    inc %rax
    add %rax, %rbx
    mov (%r14,%rbx,8), %xmm3  # A[i,j,k+1]
    
    # k-1 offset
    mov %r8, %rbx
    imul %r13, %rbx
    add %r9, %rbx
    imul %r13, %rbx
    mov %r11, %rax
    dec %rax
    add %rax, %rbx
    mov (%r14,%rbx,8), %xmm4  # A[i,j,k-1]
    
    # D_k A
    movsd %xmm0, %xmm5
    addsd %xmm4, %xmm5
    subsd %xmm0, %xmm3
    subsd %xmm0, %xmm3
    addsd %xmm5, %xmm3  # xmm3 = D_k A
    
    # B[i,j,k] = A[i,j,k] + 0.125 * (D_i A + D_j A + D_k A)
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1  # xmm1 = D_i A + D_j A + D_k A
    
    # Multiply by 0.125
    movsd .const_0125(%rip), %xmm4
    mulsd %xmm4, %xmm1
    addsd %xmm0, %xmm1  # xmm1 = A[i,j,k] + 0.125 * (...)
    
    # Calculate B index
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r11, %rax
    
    # Store to B
    movsd %xmm1, (%r15,%rax,8)
    
    inc %r11
    jmp .k_loop
    
.next_j:
    inc %r9
    jmp .j_loop
    
.next_i:
    inc %r8
    jmp .i_loop
    
.next_step:
    # Copy B to A
    mov %r13, %rax
    imul %r13, %rax
    imul %r13, %rax   # rax = n*n*n
    
    mov $0, %rbx
.copy_loop:
    cmp %rax, %rbx
    jge .copy_done
    
    movsd (%r15,%rbx,8), %xmm0
    movsd %xmm0, (%r14,%rbx,8)
    
    inc %rbx
    jmp .copy_loop
    
.copy_done:
    inc %r10
    jmp .step_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.const_0125:
    .double 0.125
