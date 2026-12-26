.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    cmp $0, %rdi
    jle .done
    cmp $3, %rsi
    jl .done
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = B
    
    lea -1(%r13), %r10  # r10 = n - 1 (loop boundary)
    movsd .LC0(%rip), %xmm7  # xmm7 = 3.0
    
    xor %rbx, %rbx      # t = 0
    
.time_loop:
    cmp %r12, %rbx
    jge .time_loop_end
    
    # First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    mov $1, %r8         # i = 1
    
.first_loop:
    cmp %r10, %r8       # while i < n-1
    jge .first_loop_end
    
    # Load A[i-1], A[i], A[i+1]
    mov %r8, %r9
    sub $1, %r9
    movsd (%r14,%r9,8), %xmm0   # A[i-1]
    movsd (%r14,%r8,8), %xmm1   # A[i]
    mov %r8, %r9
    add $1, %r9
    movsd (%r14,%r9,8), %xmm2   # A[i+1]
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm7, %xmm0
    
    movsd %xmm0, (%r15,%r8,8)
    
    add $1, %r8
    jmp .first_loop
    
.first_loop_end:
    
    # Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    mov $1, %r8         # i = 1
    
.second_loop:
    cmp %r10, %r8       # while i < n-1
    jge .second_loop_end
    
    # Load B[i-1], B[i], B[i+1]
    mov %r8, %r9
    sub $1, %r9
    movsd (%r15,%r9,8), %xmm0   # B[i-1]
    movsd (%r15,%r8,8), %xmm1   # B[i]
    mov %r8, %r9
    add $1, %r9
    movsd (%r15,%r9,8), %xmm2   # B[i+1]
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm7, %xmm0
    
    movsd %xmm0, (%r14,%r8,8)
    
    add $1, %r8
    jmp .second_loop
    
.second_loop_end:
    
    add $1, %rbx
    jmp .time_loop
    
.time_loop_end:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
.done:
    ret

.section .rodata
.LC0:
    .double 3.0
