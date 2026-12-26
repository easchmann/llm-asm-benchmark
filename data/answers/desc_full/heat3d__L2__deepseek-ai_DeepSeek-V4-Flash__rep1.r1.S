    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp            # align stack

    # Arguments:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    # Compute constants
    movq %rsi, %r8           # r8 = n
    imulq %r8, %r8           # r8 = n*n
    movq %r8, %r9            # r9 = n*n (stride for i)
    movq %rsi, %r10          # r10 = n (stride for j)
    
    # r11 = n-2 (last interior index)
    movq %rsi, %r11
    subq $2, %r11            # r11 = n-2

    # r12 = tsteps
    movq %rdi, %r12

    # Constant 0.125
    movsd .Lconst_0125(%rip), %xmm15

.Lstep_loop:
    # Pass 1: compute B from A
    # i from 1 to n-2
    movq $1, %r13            # i = 1
.Li_loop1:
    cmpq %r11, %r13
    jg .Lend_i_loop1
    
    # Compute i*n*n for base offset
    imulq %r9, %r13, %r14    # r14 = i*n*n
    
    # j from 1 to n-2
    movq $1, %rbx            # j = 1
.Lj_loop1:
    cmpq %r11, %rbx
    jg .Lend_j_loop1
    
    # Compute (i*n + j)*n = i*n*n + j*n
    imulq %r10, %rbx, %rbp   # rbp = j*n
    addq %r14, %rbp          # rbp = offset for (i,j)
    
    # k from 1 to n-2
    movq $1, %r15            # k = 1
.Lk_loop1:
    cmpq %r11, %r15
    jg .Lend_k_loop1
    
    # Compute addresses
    # A_ptr = A + rbp + k
    # B_ptr = B + rbp + k
    leaq (%rdx,%rbp), %rax   # rax = A + rbp
    addq %r15, %rax          # rax = A + rbp + k
    leaq (%rcx,%rbp), %rsi   # rsi = B + rbp
    addq %r15, %rsi          # rsi = B + rbp + k
    
    # Load central A value
    vmovsd (%rax), %xmm0      # xmm0 = A[i,j,k]
    
    # Compute sum of neighbors
    # i+1: offset + n*n
    leaq (%rax,%r9), %rdi
    vmovsd (%rdi), %xmm1     # A[i+1,j,k]
    vaddsd %xmm1, %xmm0, %xmm1  # sum = central + A[i+1]
    
    # i-1: offset - n*n
    leaq (%rax,%r9), %rdi
    negq %rdi
    addq %rax, %rdi          # compute rax - r9 properly
    vmovsd (%rax), %xmm1     # placeholder, will fix addressing
    
    # Let me redo this more carefully
    # Save original pointer
    movq %rax, %r15_temp
    
    # i+1
    movq %rax, %rdi
    addq %r9, %rdi
    vmovsd (%rdi), %xmm1
    vaddsd %xmm1, %xmm0, %xmm1  # sum = A[i,j,k] + A[i+1,j,k]
    
    # i-1
    movq %rax, %rdi
    subq %r9, %rdi
    vmovsd (%rdi), %xmm1
    vaddsd %xmm1, %xmm0, %xmm2  # sum += A[i-1,j,k]
    
    # j+1
    movq %rax, %rdi
    addq %r10, %rdi
    vmovsd (%rdi), %xmm1
    vaddsd %xmm1, %xmm2, %xmm2  # sum += A[i,j+1,k]
    
    # j-1
    movq %rax, %rdi
    subq %r10, %rdi
    vmovsd (%rdi), %xmm1
    vaddsd %xmm1, %xmm2, %xmm2  # sum += A[i,j-1,k]
    
    # k+1
    leaq 1(%rax), %rdi
    vmovsd (%rdi), %xmm1
    vaddsd %xmm1, %xmm2, %xmm2  # sum += A[i,j,k+1]
    
    # k-1
    leaq -1(%rax), %rdi
    vmovsd (%rdi), %xmm1
    vaddsd %xmm1, %xmm2, %xmm2  # sum += A[i,j,k-1]
    
    # Now compute: 6*central
    movq $6, %rdi
    cvtsi2sdq %rdi, %xmm3
    vmulsd %xmm0, %xmm3, %xmm3  # xmm3 = 6*A[i,j,k]
    
    # sum - 6*central = D_i + D_j + D_k
    vsubsd %xmm3, %xmm2, %xmm2
    
    # Multiply by 0.125
    vmulsd %xmm15, %xmm2, %xmm2
    
    # Add central
    vaddsd %xmm0, %xmm2, %xmm0
    
    # Store to B
    vmovsd %xmm0, (%rsi)
    
    incq %r15
    jmp .Lk_loop1
.Lend_k_loop1:
    incq %rbx
    jmp .Lj_loop1
.Lend_j_loop1:
    incq %r13
    jmp .Li_loop1
.Lend_i_loop1:

    # Pass 2: compute A from B
    # i from 1 to n-2
    movq $1, %r13            # i = 1
.Li_loop2:
    cmpq %r11, %r13
    jg .Lend_i_loop2
    
    imulq %r9, %r13, %r14    # r14 = i*n*n
    
    # j from 1 to n-2
    movq $1, %rbx            # j = 1
.Lj_loop2:
    cmpq %r11, %rbx
    jg .Lend_j_loop2
    
    imulq %r10, %rbx, %rbp   # rbp = j*n
    addq %r14, %rbp          # rbp = offset for (i,j)
    
    # k from 1 to n-2
    movq $1, %r15            # k = 1
.Lk_loop2:
    cmpq %r11, %r15
    jg .Lend_k_loop2
    
    # Compute addresses
    leaq (%rcx,%rbp), %rax   # rax = B + rbp
    addq %r15, %rax          # rax = B + rbp + k
    leaq (%rdx,%rbp), %rsi   # rsi = A + rbp
    addq %r15, %rsi          # rsi = A + rbp + k
    
    # Load central B value
    vmovsd (%rax), %xmm0
    
    # Compute sum of neighbors
    # Save original
    movq %rax, %rdi
    
    # i+1
    addq %r9, %rdi
    vmovsd (%rdi), %xmm1
    vaddsd %xmm1, %xmm0, %xmm1  # sum = B[i,j,k] + B[i+1,j,k]
    
    # i-1
    movq %rax, %rdi
    subq %r9, %rdi
    vmovsd (%rdi), %xmm1
    vaddsd %xmm1, %xmm0, %xmm2  # sum += B[i-1,j,k]
    
    # j+1
    movq %rax, %rdi
    addq %r10, %rdi
    vmovsd (%rdi), %xmm1
    vaddsd %xmm1, %xmm2, %xmm2  # sum += B[i,j+1,k]
    
    # j-1
    movq %rax, %rdi
    subq %r10, %rdi
    vmovsd (%rdi), %xmm1
    vaddsd %xmm1, %xmm2, %xmm2  # sum += B[i,j-1,k]
    
    # k+1
    leaq 1(%rax), %rdi
    vmovsd (%rdi), %xmm1
    vaddsd %xmm1, %xmm2, %xmm2  # sum += B[i,j,k+1]
    
    # k-1
    leaq -1(%rax), %rdi
    vmovsd (%rdi), %xmm1
    vaddsd %xmm1, %xmm2, %xmm2  # sum += B[i,j,k-1]
    
    # 6*central
    movq $6, %rdi
    cvtsi2sdq %rdi, %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
    
    # Multiply by 0.125
    vmulsd %xmm15, %xmm2, %xmm2
    
    # Add central
    vaddsd %xmm0, %xmm2, %xmm0
    
    # Store to A
    vmovsd %xmm0, (%rsi)
    
    incq %r15
    jmp .Lk_loop2
.Lend_k_loop2:
    incq %rbx
    jmp .Lj_loop2
.Lend_j_loop2:
    incq %r13
    jmp .Li_loop2
.Lend_i_loop2:

    # Decrement tsteps
    decq %r12
    jnz .Lstep_loop

    # Restore registers and return
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.Lconst_0125:
    .double 0.125

    .size heat3d, .-heat3d
