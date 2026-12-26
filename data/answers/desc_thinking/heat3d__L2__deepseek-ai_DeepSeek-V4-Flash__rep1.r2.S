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
    
    # Compute n^2 and n as multiples
    mov %rbx, %rax
    imul %rbx, %rax         # rax = n^2
    mov %rax, %r15          # r15 = n^2 (i stride)
    
    mov %rbx, %r11          # r11 = n (j stride)
    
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
    
    # Loop over k from 1 to n-2
    mov $1, %rdi
.k_loop:
    cmp %r10, %rdi
    jg .end_k_loop
    
    # Compute base index = (i*n + j)*n + k
    # = i*n^2 + j*n + k
    mov %rax, %r9           # i
    imul %r15, %r9          # i*n^2
    mov %rsi, %rcx          # j
    imul %r11, %rcx         # j*n
    add %rcx, %r9           # i*n^2 + j*n
    add %rdi, %r9           # i*n^2 + j*n + k
    
    # Load center value
    movsd (%r13,%r9,8), %xmm0   # A[i,j,k]
    
    # Compute D_i = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    # A[i+1,j,k]: index = base + n^2
    mov %r9, %rcx
    add %r15, %rcx
    movsd (%r13,%rcx,8), %xmm1
    
    # A[i-1,j,k]: index = base - n^2
    mov %r9, %rcx
    sub %r15, %rcx
    movsd (%r13,%rcx,8), %xmm2
    
    # Compute D_i
    movsd %xmm0, %xmm3
    addsd %xmm0, %xmm3      # 2*A
    subsd %xmm3, %xmm1      # A[i+1] - 2*A
    addsd %xmm2, %xmm1      # D_i = A[i+1] - 2*A + A[i-1]
    
    # Compute D_j = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    # A[i,j+1,k]: index = base + n
    mov %r9, %rcx
    add %r11, %rcx
    movsd (%r13,%rcx,8), %xmm2
    
    # A[i,j-1,k]: index = base - n
    mov %r9, %rcx
    sub %r11, %rcx
    movsd (%r13,%rcx,8), %xmm3
    
    # Compute D_j
    movsd %xmm0, %xmm4
    addsd %xmm0, %xmm4      # 2*A
    subsd %xmm4, %xmm2      # A[i,j+1] - 2*A
    addsd %xmm3, %xmm2      # D_j
    
    # Compute D_k = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    # A[i,j,k+1]: index = base + 1
    mov %r9, %rcx
    add $1, %rcx
    movsd (%r13,%rcx,8), %xmm3
    
    # A[i,j,k-1]: index = base - 1
    mov %r9, %rcx
    sub $1, %rcx
    movsd (%r13,%rcx,8), %xmm4
    
    # Compute D_k
    movsd %xmm0, %xmm5
    addsd %xmm0, %xmm5      # 2*A
    subsd %xmm5, %xmm3      # A[i,j,k+1] - 2*A
    addsd %xmm4, %xmm3      # D_k
    
    # Sum D_i + D_j + D_k
    addsd %xmm2, %xmm1      # D_i + D_j
    addsd %xmm3, %xmm1      # D_i + D_j + D_k
    
    # Multiply by 0.125
    mulsd %xmm15, %xmm1
    
    # B[i,j,k] = A[i,j,k] + result
    movsd %xmm0, %xmm4
    addsd %xmm1, %xmm4
    movsd %xmm4, (%r14,%r9,8)
    
    # Increment k
    inc %rdi
    jmp .k_loop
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
    # Loop over i from 1 to n-2
    mov $1, %rax
.i2_loop:
    cmp %r10, %rax
    jg .end_i2_loop
    
    # Loop over j from 1 to n-2
    mov $1, %rsi
.j2_loop:
    cmp %r10, %rsi
    jg .end_j2_loop
    
    # Loop over k from 1 to n-2
    mov $1, %rdi
.k2_loop:
    cmp %r10, %rdi
    jg .end_k2_loop
    
    # Compute index
    mov %rax, %r9
    imul %r15, %r9          # i*n^2
    mov %rsi, %rcx
    imul %r11, %rcx         # j*n
    add %rcx, %r9
    add %rdi, %r9
    
    # Copy B to A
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
