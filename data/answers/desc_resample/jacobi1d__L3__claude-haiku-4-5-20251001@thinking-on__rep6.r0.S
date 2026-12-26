.globl jacobi1d
jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Push callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    
    mov %rdi, %r12  # r12 = tsteps
    mov %rsi, %r13  # r13 = n
    mov %rdx, %rbx  # rbx = A
    mov %rcx, %r14  # r14 = B
    
    # Calculate n-1 for boundary checking
    mov %r13, %r11
    dec %r11         # r11 = n - 1
    
    # Load the constant 3.0 once
    movsd div3(%rip), %xmm3
    
.time_loop:
    # Update B first: for i = 1 to n-2, B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    mov $1, %rax    # i = 1
    
.b_update_loop:
    cmp %r11, %rax
    jge .a_update_start
    
    # Load A[i-1], A[i], A[i+1] and sum
    movsd -8(%rbx, %rax, 8), %xmm0  # xmm0 = A[i-1]
    addsd (%rbx, %rax, 8), %xmm0    # xmm0 += A[i]
    addsd 8(%rbx, %rax, 8), %xmm0   # xmm0 += A[i+1]
    
    # Divide by 3
    divsd %xmm3, %xmm0
    
    # Store in B[i]
    movsd %xmm0, (%r14, %rax, 8)
    
    inc %rax
    jmp .b_update_loop

.a_update_start:
    # Update A: for i = 1 to n-2, A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    mov $1, %rax    # i = 1
    
.a_update_loop:
    cmp %r11, %rax
    jge .time_step_done
    
    # Load B[i-1], B[i], B[i+1] and sum
    movsd -8(%r14, %rax, 8), %xmm0  # xmm0 = B[i-1]
    addsd (%r14, %rax, 8), %xmm0    # xmm0 += B[i]
    addsd 8(%r14, %rax, 8), %xmm0   # xmm0 += B[i+1]
    
    # Divide by 3
    divsd %xmm3, %xmm0
    
    # Store in A[i]
    movsd %xmm0, (%rbx, %rax, 8)
    
    inc %rax
    jmp .a_update_loop

.time_step_done:
    dec %r12        # tsteps--
    jnz .time_loop
    
    # Pop callee-saved registers
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.align 3
div3:
    .double 3.0
