.global jacobi2d

.text
jacobi2d:
    # Arguments (System V x86-64 calling convention):
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer)
    # rcx = B (pointer)
    
    # Setup
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %r15        # r15 = B
    
    # If tsteps <= 0, return immediately
    test %r12, %r12
    jle .done
    
    # movsd constant 0.2 into xmm15 for reuse
    mov $0x3fc99999, %eax
    mov $0x9999999a, %edx
    movq %rax, %xmm15
    shlq $32, %rdx
    orq %rdx, %rax
    movq %rax, %xmm15
    # xmm15 = 0.2
    
.tstep_loop:
    # For each timestep, do B = f(A), then A = f(B)
    
    # First: B = f(A)
    mov %r14, %rdx        # rdx = A (source)
    mov %r15, %rcx        # rcx = B (destination)
    call .jacobi_step
    
    # Second: A = f(B)
    mov %r15, %rdx        # rdx = B (source)
    mov %r14, %rcx        # rcx = A (destination)
    call .jacobi_step
    
    dec %r12
    jnz .tstep_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Jacobi step subroutine
# rdx = source matrix
# rcx = destination matrix
# r13 = n
# xmm15 = 0.2
.jacobi_step:
    push %rbx
    push %r8
    push %r9
    push %r10
    push %r11
    
    # Loop over interior elements (i from 1 to n-2, j from 1 to n-2)
    mov $1, %r8            # r8 = i
    
.i_loop:
    cmp %r13, %r8
    jge .i_loop_end
    add $2, %r8            # We'll check i < n-1 at the end
    cmp $0, %r8
    jle .i_loop_skip
    
    # Actually, let me rewrite this more carefully
    mov $1, %r8            # i = 1
    
.i_loop2:
    mov %r13, %r9
    sub $1, %r9            # n-1
    cmp %r9, %r8
    jge .i_loop_end
    
    mov $1, %r9            # j = 1
    
.j_loop:
    mov %r13, %r10
    sub $1, %r10           # n-1
    cmp %r10, %r9
    jge .j_loop_end
    
    # Compute destination index: i*n + j
    mov %r8, %r10
    imul %r13, %r10
    add %r9, %r10          # r10 = i*n + j
    
    # Load A[i,j], A[i-1,j], A[i+1,j], A[i,j-1], A[i,j+1]
    movsd (%rdx,%r10,8), %xmm0      # A[i,j]
    
    # A[i-1,j]: (i-1)*n + j
    mov %r8, %r11
    dec %r11
    imul %r13, %r11
    add %r9, %r11
    movsd (%rdx,%r11,8), %xmm1      # A[i-1,j]
    
    # A[i+1,j]: (i+1)*n + j
    mov %r8, %r11
    inc %r11
    imul %r13, %r11
    add %r9, %r11
    movsd (%rdx,%r11,8), %xmm2      # A[i+1,j]
    
    # A[i,j-1]: i*n + (j-1)
    mov %r8, %r11
    imul %r13, %r11
    mov %r9, %rbx
    dec %rbx
    add %rbx, %r11
    movsd (%rdx,%r11,8), %xmm3      # A[i,j-1]
    
    # A[i,j+1]: i*n + (j+1)
    mov %r8, %r11
    imul %r13, %r11
    mov %r9, %rbx
    inc %rbx
    add %rbx, %r11
    movsd (%rdx,%r11,8), %xmm4      # A[i,j+1]
    
    # Sum: xmm0 + xmm1 + xmm2 + xmm3 + xmm4
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    # Store in B[i,j]
    movsd %xmm0, (%rcx,%r10,8)
    
    inc %r9
    jmp .j_loop
    
.j_loop_end:
    inc %r8
    jmp .i_loop2
    
.i_loop_end:
    pop %r11
    pop %r10
    pop %r9
    pop %r8
    pop %rbx
    ret
