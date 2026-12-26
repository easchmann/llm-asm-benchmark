.globl jacobi2d
.section .text

jacobi2d:
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer)
    # rcx = B (pointer)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12          # r12 = tsteps
    mov %rsi, %r13          # r13 = n
    mov %rdx, %r14          # r14 = A
    mov %rcx, %r15          # r15 = B
    
    # Compute 0.2 as a double
    movsd .LC0(%rip), %xmm7 # xmm7 = 0.2
    
    test %r12, %r12
    jle .Ldone
    
.Ltstep_loop:
    # First phase: B[i][j] <- 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    mov $1, %rbx            # i = 1
    
.Lloop_i_first:
    cmp %r13, %rbx
    jge .Lfirst_phase_done
    
    # Check if i >= n-1
    mov %r13, %rax
    dec %rax
    cmp %rax, %rbx
    jge .Lfirst_phase_done
    
    mov $1, %r8             # j = 1
    
.Lloop_j_first:
    cmp %r13, %r8
    jge .Lnext_i_first
    
    # Check if j >= n-1
    mov %r13, %rax
    dec %rax
    cmp %rax, %r8
    jge .Lnext_i_first
    
    # Compute index: i*n + j
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    
    # Load A[i][j]
    movsd (%r14,%rax,8), %xmm0
    
    # Load A[i][j-1]
    mov %r8, %r9
    dec %r9
    mov %rbx, %r10
    imul %r13, %r10
    add %r9, %r10
    addsd (%r14,%r10,8), %xmm0
    
    # Load A[i][j+1]
    mov %r8, %r9
    inc %r9
    mov %rbx, %r10
    imul %r13, %r10
    add %r9, %r10
    addsd (%r14,%r10,8), %xmm0
    
    # Load A[i+1][j]
    mov %rbx, %r9
    inc %r9
    imul %r13, %r9
    add %r8, %r9
    addsd (%r14,%r9,8), %xmm0
    
    # Load A[i-1][j]
    mov %rbx, %r9
    dec %r9
    imul %r13, %r9
    add %r8, %r9
    addsd (%r14,%r9,8), %xmm0
    
    # Multiply by 0.2
    mulsd %xmm7, %xmm0
    
    # Store to B[i][j]
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    movsd %xmm0, (%r15,%rax,8)
    
    inc %r8
    jmp .Lloop_j_first
    
.Lnext_i_first:
    inc %rbx
    jmp .Lloop_i_first
    
.Lfirst_phase_done:
    
    # Second phase: A[i][j] <- 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    mov $1, %rbx            # i = 1
    
.Lloop_i_second:
    cmp %r13, %rbx
    jge .Lsecond_phase_done
    
    # Check if i >= n-1
    mov %r13, %rax
    dec %rax
    cmp %rax, %rbx
    jge .Lsecond_phase_done
    
    mov $1, %r8             # j = 1
    
.Lloop_j_second:
    cmp %r13, %r8
    jge .Lnext_i_second
    
    # Check if j >= n-1
    mov %r13, %rax
    dec %rax
    cmp %rax, %r8
    jge .Lnext_i_second
    
    # Compute index: i*n + j
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    
    # Load B[i][j]
    movsd (%r15,%rax,8), %xmm0
    
    # Load B[i][j-1]
    mov %r8, %r9
    dec %r9
    mov %rbx, %r10
    imul %r13, %r10
    add %r9, %r10
    addsd (%r15,%r10,8), %xmm0
    
    # Load B[i][j+1]
    mov %r8, %r9
    inc %r9
    mov %rbx, %r10
    imul %r13, %r10
    add %r9, %r10
    addsd (%r15,%r10,8), %xmm0
    
    # Load B[i+1][j]
    mov %rbx, %r9
    inc %r9
    imul %r13, %r9
    add %r8, %r9
    addsd (%r15,%r9,8), %xmm0
    
    # Load B[i-1][j]
    mov %rbx, %r9
    dec %r9
    imul %r13, %r9
    add %r8, %r9
    addsd (%r15,%r9,8), %xmm0
    
    # Multiply by 0.2
    mulsd %xmm7, %xmm0
    
    # Store to A[i][j]
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    movsd %xmm0, (%r14,%rax,8)
    
    inc %r8
    jmp .Lloop_j_second
    
.Lnext_i_second:
    inc %rbx
    jmp .Lloop_i_second
    
.Lsecond_phase_done:
    
    dec %r12
    jnz .Ltstep_loop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.LC0: .double 0.2
