.globl heat3d

heat3d:
    # Arguments (System V x86-64):
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Store parameters in callee-saved registers
    mov %rdi, %r12  # r12 = tsteps
    mov %rsi, %r13  # r13 = n
    mov %rdx, %r14  # r14 = A
    mov %rcx, %r15  # r15 = B
    
    # Load constant 0.125 into xmm15
    movsd .LC0(%rip), %xmm15
    
    xor %rbx, %rbx  # rbx = timestep counter
    
.tstep_loop:
    cmp %rbx, %r12
    jge .done
    
    # === FIRST PASS: B = f(A) ===
    
    mov $1, %r8  # i = 1
.i1:
    mov %r13, %r11
    sub $1, %r11    # r11 = n - 1 (upper bound for i)
    cmp %r8, %r11
    jle .i1_done
    
    mov $1, %r9  # j = 1
.j1:
    mov %r13, %r11
    sub $1, %r11
    cmp %r9, %r11
    jle .j1_done
    
    mov $1, %r10  # k = 1
.k1:
    mov %r13, %r11
    sub $1, %r11
    cmp %r10, %r11
    jle .k1_done
    
    # Calculate index: (i*n + j)*n + k
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    
    # Load center value
    movsd (%r14, %rax, 8), %xmm0  # xmm0 = A[i,j,k]
    
    # Initialize sum accumulator
    xorpd %xmm1, %xmm1
    
    # Compute n^2
    mov %r13, %rcx
    imul %r13, %rcx
    
    # Compute (A[i+1,j,k] + A[i-1,j,k] - 2*A[i,j,k])
    mov %rax, %r11
    add %rcx, %r11
    movsd (%r14, %r11, 8), %xmm2
    
    mov %rax, %r11
    sub %rcx, %r11
    movsd (%r14, %r11, 8), %xmm3
    
    addsd %xmm2, %xmm3
    movsd %xmm0, %xmm4
    addsd %xmm0, %xmm4  # xmm4 = 2*A[i,j,k]
    subsd %xmm4, %xmm3
    addsd %xmm3, %xmm1
    
    # Compute (A[i,j+1,k] + A[i,j-1,k] - 2*A[i,j,k])
    mov %rax, %r11
    add %r13, %r11
    movsd (%r14, %r11, 8), %xmm2
    
    mov %rax, %r11
    sub %r13, %r11
    movsd (%r14, %r11, 8), %xmm3
    
    addsd %xmm2, %xmm3
    subsd %xmm4, %xmm3
    addsd %xmm3, %xmm1
    
    # Compute (A[i,j,k+1] + A[i,j,k-1] - 2*A[i,j,k])
    mov %rax, %r11
    add $1, %r11
    movsd (%r14, %r11, 8), %xmm2
    
    mov %rax, %r11
    sub $1, %r11
    movsd (%r14, %r11, 8), %xmm3
    
    addsd %xmm2, %xmm3
    subsd %xmm4, %xmm3
    addsd %xmm3, %xmm1
    
    # Multiply by 0.125 and add center
    mulsd %xmm15, %xmm1
    addsd %xmm0, %xmm1
    
    # Store in B[i,j,k]
    movsd %xmm1, (%r15, %rax, 8)
    
    inc %r10
    jmp .k1
.k1_done:
    inc %r9
    jmp .j1
.j1_done:
    inc %r8
    jmp .i1
.i1_done:
    
    # === SECOND PASS: A = f(B) ===
    
    mov $1, %r8
.i2:
    mov %r13, %r11
    sub $1, %r11
    cmp %r8, %r11
    jle .i2_done
    
    mov $1, %r9
.j2:
    mov %r13, %r11
    sub $1, %r11
    cmp %r9, %r11
    jle .j2_done
    
    mov $1, %r10
.k2:
    mov %r13, %r11
    sub $1, %r11
    cmp %r10, %r11
    jle .k2_done
    
    # Calculate index
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    
    # Load center value from B
    movsd (%r15, %rax, 8), %xmm0
    
    xorpd %xmm1, %xmm1
    
    mov %r13, %rcx
    imul %r13, %rcx
    
    # B[i+1,j,k] and B[i-1,j,k]
    mov %rax, %r11
    add %rcx, %r11
    movsd (%r15, %r11, 8), %xmm2
    
    mov %rax, %r11
    sub %rcx, %r11
    movsd (%r15, %r11, 8), %xmm3
    
    addsd %xmm2, %xmm3
    movsd %xmm0, %xmm4
    addsd %xmm0, %xmm4
    subsd %xmm4, %xmm3
    addsd %xmm3, %xmm1
    
    # B[i,j+1,k] and B[i,j-1,k]
    mov %rax, %r11
    add %r13, %r11
    movsd (%r15, %r11, 8), %xmm2
    
    mov %rax, %r11
    sub %r13, %r11
    movsd (%r15, %r11, 8), %xmm3
    
    addsd %xmm2, %xmm3
    subsd %xmm4, %xmm3
    addsd %xmm3, %xmm1
    
    # B[i,j,k+1] and B[i,j,k-1]
    mov %rax, %r11
    add $1, %r11
    movsd (%r15, %r11, 8), %xmm2
    
    mov %rax, %r11
    sub $1, %r11
    movsd (%r15, %r11, 8), %xmm3
    
    addsd %xmm2, %xmm3
    subsd %xmm4, %xmm3
    addsd %xmm3, %xmm1
    
    mulsd %xmm15, %xmm1
    addsd %xmm0, %xmm1
    
    # Store in A[i,j,k]
    movsd %xmm1, (%r14, %rax, 8)
    
    inc %r10
    jmp .k2
.k2_done:
    inc %r9
    jmp .j2
.j2_done:
    inc %r8
    jmp .i2
.i2_done:
    
    inc %rbx
    jmp .tstep_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    leave
    ret

.LC0:
    .double 0.125
