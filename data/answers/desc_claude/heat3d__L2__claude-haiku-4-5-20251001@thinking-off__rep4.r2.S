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
    sub $8, %rsp           # Align stack to 16 bytes
    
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
    
    # Iterate over interior points: 1 <= i,j,k <= n-2
    mov $1, %r8       # i = 1
    
.i_loop:
    mov %r13, %rax
    sub $2, %rax      # rax = n - 2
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
    movsd (%r14,%rax,8), %xmm0
    
    # Calculate D_i A = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    # i+1 offset: ((i+1)*n + j)*n + k
    mov %r8, %rbx
    add $1, %rbx
    imul %r13, %rbx
    add %r9, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r14,%rbx,8), %xmm1  # A[i+1,j,k]
    
    # i-1 offset: ((i-1)*n + j)*n + k
    mov %r8, %rbx
    sub $1, %rbx
    imul %r13, %rbx
    add %r9, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r14,%rbx,8), %xmm2  # A[i-1,j,k]
    
    # D_i A = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    addsd %xmm2, %xmm1
    movapd %xmm0, %xmm3
    mulsd .const_2(%rip), %xmm3
    subsd %xmm3, %xmm1  # xmm1 = D_i A
    
    # Calculate D_j A = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    # j+1 offset: (i*n + (j+1))*n + k
    mov %r8, %rbx
    imul %r13, %rbx
    mov %r9, %rax
    add $1, %rax
    add %rax, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r14,%rbx,8), %xmm2  # A[i,j+1,k]
    
    # j-1 offset: (i*n + (j-1))*n + k
    mov %r8, %rbx
    imul %r13, %rbx
    mov %r9, %rax
    sub $1, %rax
    add %rax, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    movsd (%r14,%rbx,8), %xmm3  # A[i,j-1,k]
    
    # D_j A
    addsd %xmm3, %xmm2
    movapd %xmm0, %xmm4
    mulsd .const_2(%rip), %xmm4
    subsd %xmm4, %xmm2  # xmm2 = D_j A
    
    # Calculate D_k A = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    # k+1 offset: (i*n + j)*n + (k+1)
    mov %r8, %rbx
    imul %r13, %rbx
    add %r9, %rbx
    imul %r13, %rbx
    mov %r11, %rax
    add $1, %rax
    add %rax, %rbx
    movsd (%r14,%rbx,8), %xmm3  # A[i,j,k+1]
    
    # k-1 offset: (i*n + j)*n + (k-1)
    mov %r8, %rbx
    imul %r13, %rbx
    add %r9, %rbx
    imul %r13, %rbx
    mov %r11, %rax
    sub $1, %rax
    add %rax, %rbx
    movsd (%r14,%rbx,8), %xmm4  # A[i,j,k-1]
    
    # D_k A
    addsd %xmm4, %xmm3
    movapd %xmm0, %xmm5
    mulsd .const_2(%rip), %xmm5
    subsd %xmm5, %xmm3  # xmm3 = D_k A
    
    # B[i,j,k] = A[i,j,k] + 0.125 * (D_i A + D_j A + D_k A)
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1  # xmm1 = D_i A + D_j A + D_k A
    
    # Multiply by 0.125
    mulsd .const_0125(%rip), %xmm1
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
    # Copy B to A (interior points only)
    mov $1, %r8       # i = 1
    
.copy_i_loop:
    mov %r13, %rax
    sub $2, %rax
    cmp %rax, %r8
    jg .copy_done
    
    mov $1, %r9       # j = 1
    
.copy_j_loop:
    mov %r13, %rax
    sub $2, %rax
    cmp %rax, %r9
    jg .copy_next_i
    
    mov $1, %r11      # k = 1
    
.copy_k_loop:
    mov %r13, %rax
    sub $2, %rax
    cmp %rax, %r11
    jg .copy_next_j
    
    # Calculate index
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r11, %rax
    
    # Copy B[i,j,k] to A[i,j,k]
    movsd (%r15,%rax,8), %xmm0
    movsd %xmm0, (%r14,%rax,8)
    
    inc %r11
    jmp .copy_k_loop
    
.copy_next_j:
    inc %r9
    jmp .copy_j_loop
    
.copy_next_i:
    inc %r8
    jmp .copy_i_loop
    
.copy_done:
    inc %r10
    jmp .step_loop
    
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
.const_0125:
    .double 0.125
.const_2:
    .double 2.0
