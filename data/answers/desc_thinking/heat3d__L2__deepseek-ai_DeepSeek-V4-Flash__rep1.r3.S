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
    
    # Save parameters
    mov %rdi, %r12          # tsteps
    mov %rsi, %rbx          # n (original n)
    mov %rdx, %r13          # A
    mov %rcx, %r14          # B
    
    # Compute constants
    movsd .L_0_125(%rip), %xmm15  # 0.125
    
    # Compute n^2 = n*n
    mov %rbx, %rax
    imul %rbx, %rax         # rax = n^2
    mov %rax, %r15          # r15 = n^2
    
    # Interior bounds: 1 to n-2
    mov %rbx, %r10
    sub $2, %r10            # r10 = n-2 (max interior index)
    
    # Time step loop
    xor %rbp, %rbp          # step counter
.time_step_loop:
    cmp %r12, %rbp
    jge .done
    
    # Step 1: B = A + 0.125*(D_i A + D_j A + D_k A)
    # Loop over i from 1 to n-2
    mov $1, %rax
.i_loop:
    cmp %r10, %rax
    jg .end_i_loop
    
    # Loop over j from 1 to n-2
    mov $1, %rsi
.j_loop:
    cmp %r10, %rsi
    jg .end_j_loop
    
    # Loop over k from 1 to n-2, processing 4 elements at a time
    mov $1, %rdi
.k_loop:
    # Check if we can process 4 elements
    lea 3(%rdi), %r11
    cmp %r10, %r11
    jg .k_scalar
    
    # Compute base index = (i*n + j)*n + k
    mov %rax, %r9
    imul %r15, %r9          # i*n^2
    mov %rsi, %rcx
    imul %rbx, %rcx         # j*n
    add %rcx, %r9           # i*n^2 + j*n
    add %rdi, %r9           # i*n^2 + j*n + k
    
    # Load 4 elements of A[i,j,k:k+3]
    movupd (%r13,%r9,8), %xmm0
    
    # Compute D_i = A[i+1] - 2*A[i] + A[i-1]
    mov %r9, %rcx
    add %r15, %rcx
    movupd (%r13,%rcx,8), %xmm1  # A[i+1,j,k:k+3]
    
    mov %r9, %rcx
    sub %r15, %rcx
    movupd (%r13,%rcx,8), %xmm2  # A[i-1,j,k:k+3]
    
    # D_i = A[i+1] + A[i-1] - 2*A[i]
    addpd %xmm2, %xmm1
    movapd %xmm0, %xmm3
    addpd %xmm0, %xmm3
    subpd %xmm3, %xmm1
    
    # Compute D_j = A[i,j+1] - 2*A[i,j] + A[i,j-1]
    mov %r9, %rcx
    add %rbx, %rcx
    movupd (%r13,%rcx,8), %xmm2  # A[i,j+1,k:k+3]
    
    mov %r9, %rcx
    sub %rbx, %rcx
    movupd (%r13,%rcx,8), %xmm3  # A[i,j-1,k:k+3]
    
    # D_j = A[i,j+1] + A[i,j-1] - 2*A[i,j]
    addpd %xmm3, %xmm2
    movapd %xmm0, %xmm4
    addpd %xmm0, %xmm4
    subpd %xmm4, %xmm2
    
    # Compute D_k = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    mov %r9, %rcx
    add $1, %rcx
    movupd (%r13,%rcx,8), %xmm3  # A[i,j,k+1:k+4]
    
    mov %r9, %rcx
    sub $1, %rcx
    movupd (%r13,%rcx,8), %xmm4  # A[i,j,k-1:k+2]
    
    # D_k = A[i,j,k+1] + A[i,j,k-1] - 2*A[i,j,k]
    addpd %xmm4, %xmm3
    movapd %xmm0, %xmm5
    addpd %xmm0, %xmm5
    subpd %xmm5, %xmm3
    
    # Sum D_i + D_j + D_k
    addpd %xmm2, %xmm1
    addpd %xmm3, %xmm1
    
    # Multiply by 0.125
    mulpd %xmm15, %xmm1
    
    # B[i,j,k:k+3] = A[i,j,k:k+3] + result
    addpd %xmm0, %xmm1
    movupd %xmm1, (%r14,%r9,8)
    
    # Increment k by 4
    add $4, %rdi
    jmp .k_loop
    
.k_scalar:
    # Handle remaining k elements
    cmp %r10, %rdi
    jg .end_k_loop
    
    # Compute base index
    mov %rax, %r9
    imul %r15, %r9          # i*n^2
    mov %rsi, %rcx
    imul %rbx, %rcx         # j*n
    add %rcx, %r9
    add %rdi, %r9
    
    # Load center value
    movsd (%r13,%r9,8), %xmm0   # A[i,j,k]
    
    # D_i = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    mov %r9, %rcx
    add %r15, %rcx
    movsd (%r13,%rcx,8), %xmm1
    
    mov %r9, %rcx
    sub %r15, %rcx
    movsd (%r13,%rcx,8), %xmm2
    
    movsd %xmm0, %xmm3
    addsd %xmm0, %xmm3
    subsd %xmm3, %xmm1
    addsd %xmm2, %xmm1
    
    # D_j = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    mov %r9, %rcx
    add %rbx, %rcx
    movsd (%r13,%rcx,8), %xmm2
    
    mov %r9, %rcx
    sub %rbx, %rcx
    movsd (%r13,%rcx,8), %xmm3
    
    movsd %xmm0, %xmm4
    addsd %xmm0, %xmm4
    subsd %xmm4, %xmm2
    addsd %xmm3, %xmm2
    
    # D_k = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    mov %r9, %rcx
    add $1, %rcx
    movsd (%r13,%rcx,8), %xmm3
    
    mov %r9, %rcx
    sub $1, %rcx
    movsd (%r13,%rcx,8), %xmm4
    
    movsd %xmm0, %xmm5
    addsd %xmm0, %xmm5
    subsd %xmm5, %xmm3
    addsd %xmm4, %xmm3
    
    # Sum and scale
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd %xmm15, %xmm1
    
    # B[i,j,k] = A[i,j,k] + result
    movsd %xmm0, %xmm4
    addsd %xmm1, %xmm4
    movsd %xmm4, (%r14,%r9,8)
    
    # Increment k
    inc %rdi
    jmp .k_scalar
    
.end_k_loop:
    # Increment j
    inc %rsi
    jmp .j_loop
.end_j_loop:
    # Increment i
    inc %rax
    jmp .i_loop
.end_i_loop:
    
    # Step 2: Copy B back to A (only interior points)
    mov $1, %rax
.i2_loop:
    cmp %r10, %rax
    jg .end_i2_loop
    
    mov $1, %rsi
.j2_loop:
    cmp %r10, %rsi
    jg .end_j2_loop
    
    mov $1, %rdi
.k2_loop:
    cmp %r10, %rdi
    jg .end_k2_loop
    
    # Compute index
    mov %rax, %r9
    imul %r15, %r9          # i*n^2
    mov %rsi, %rcx
    imul %rbx, %rcx         # j*n
    add %rcx, %r9
    add %rdi, %r9
    
    # Copy B to A (scalar for simplicity)
    movsd (%r14,%r9,8), %xmm0
    movsd %xmm0, (%r13,%r9,8)
    
    inc %rdi
    jmp .k2_loop
.end_k2_loop:
    inc %rsi
    jmp .j2_loop
.end_j2_loop:
    inc %rax
    jmp .i2_loop
.end_i2_loop:
    
    # Next time step
    inc %rbp
    jmp .time_step_loop
    
.done:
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
