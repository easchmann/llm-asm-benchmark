.text
.globl heat3d
heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments (System V AMD64 ABI):
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Save arguments to callee-saved registers
    mov %rdi, %r12  # r12 = tsteps
    mov %rsi, %r13  # r13 = n
    mov %rdx, %r14  # r14 = A
    mov %rcx, %r15  # r15 = B
    
    # Precompute n^2 for stride calculations
    mov %r13, %r10
    imul %r13, %r10
    
    # Time step loop
    xor %r11d, %r11d
.time_loop:
    cmp %r11, %r12
    jge .time_loop_end
    
    # ==== FIRST PASS: B <- f(A) ====
    mov $1, %r8
.loop_i1:
    mov %r13, %rax
    sub $1, %rax     # rax = n-1
    cmp %rax, %r8
    jge .loop_i1_end
    
    mov $1, %r9
.loop_j1:
    cmp %rax, %r9
    jge .loop_j1_end
    
    mov $1, %rcx
.loop_k1:
    cmp %rax, %rcx
    jge .loop_k1_end
    
    # Calculate linear index: idx = i*n^2 + j*n + k
    mov %r8, %rdx
    imul %r13, %rdx  # rdx = i*n
    add %r9, %rdx    # rdx = i*n + j
    imul %r13, %rdx  # rdx = (i*n+j)*n
    add %rcx, %rdx   # rdx = (i*n+j)*n + k
    
    # Load center value: A[i][j][k]
    movsd (%r14, %rdx, 8), %xmm0
    
    # Load all 6 neighbors
    mov %rdx, %rbx
    add %r10, %rbx
    movsd (%r14, %rbx, 8), %xmm1  # A[i+1][j][k]
    
    mov %rdx, %rbx
    sub %r10, %rbx
    movsd (%r14, %rbx, 8), %xmm2  # A[i-1][j][k]
    
    lea (%rdx, %r13), %rbx
    movsd (%r14, %rbx, 8), %xmm3  # A[i][j+1][k]
    
    mov %rdx, %rbx
    sub %r13, %rbx
    movsd (%r14, %rbx, 8), %xmm4  # A[i][j-1][k]
    
    lea 1(%rdx), %rbx
    movsd (%r14, %rbx, 8), %xmm5  # A[i][j][k+1]
    
    lea -1(%rdx), %rbx
    movsd (%r14, %rbx, 8), %xmm6  # A[i][j][k-1]
    
    # Compute: result = 0.25*A[i][j][k] + 0.125*(sum of 6 neighbors)
    addsd %xmm2, %xmm1  # sum i-neighbors
    addsd %xmm4, %xmm3  # sum j-neighbors
    addsd %xmm6, %xmm5  # sum k-neighbors
    addsd %xmm3, %xmm1  # accumulate
    addsd %xmm5, %xmm1  # xmm1 = sum of all 6 neighbors
    
    movsd .const_0_125(%rip), %xmm7
    mulsd %xmm7, %xmm1  # xmm1 *= 0.125
    
    movsd .const_0_25(%rip), %xmm7
    mulsd %xmm7, %xmm0  # xmm0 *= 0.25
    
    addsd %xmm1, %xmm0  # final result
    
    # Store in B[i][j][k]
    movsd %xmm0, (%r15, %rdx, 8)
    
    inc %rcx
    jmp .loop_k1
.loop_k1_end:
    inc %r9
    jmp .loop_j1
.loop_j1_end:
    inc %r8
    jmp .loop_i1
.loop_i1_end:
    
    # ==== SECOND PASS: A <- f(B) ====
    mov $1, %r8
.loop_i2:
    mov %r13, %rax
    sub $1, %rax
    cmp %rax, %r8
    jge .loop_i2_end
    
    mov $1, %r9
.loop_j2:
    cmp %rax, %r9
    jge .loop_j2_end
    
    mov $1, %rcx
.loop_k2:
    cmp %rax, %rcx
    jge .loop_k2_end
    
    # Calculate linear index
    mov %r8, %rdx
    imul %r13, %rdx
    add %r9, %rdx
    imul %r13, %rdx
    add %rcx, %rdx
    
    # Load center value from B
    movsd (%r15, %rdx, 8), %xmm0
    
    # Load neighbors from B
    mov %rdx, %rbx
    add %r10, %rbx
    movsd (%r15, %rbx, 8), %xmm1
    
    mov %rdx, %rbx
    sub %r10, %rbx
    movsd (%r15, %rbx, 8), %xmm2
    
    lea (%rdx, %r13), %rbx
    movsd (%r15, %rbx, 8), %xmm3
    
    mov %rdx, %rbx
    sub %r13, %rbx
    movsd (%r15, %rbx, 8), %xmm4
    
    lea 1(%rdx), %rbx
    movsd (%r15, %rbx, 8), %xmm5
    
    lea -1(%rdx), %rbx
    movsd (%r15, %rbx, 8), %xmm6
    
    # Compute result (same formula with B instead of A)
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    movsd .const_0_125(%rip), %xmm7
    mulsd %xmm7, %xmm1
    
    movsd .const_0_25(%rip), %xmm7
    mulsd %xmm7, %xmm0
    
    addsd %xmm1, %xmm0
    
    # Store result in A[i][j][k]
    movsd %xmm0, (%r14, %rdx, 8)
    
    inc %rcx
    jmp .loop_k2
.loop_k2_end:
    inc %r9
    jmp .loop_j2
.loop_j2_end:
    inc %r8
    jmp .loop_i2
.loop_i2_end:
    
    inc %r11
    jmp .time_loop
    
.time_loop_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.const_0_125:
    .double 0.125
.const_0_25:
    .double 0.25
