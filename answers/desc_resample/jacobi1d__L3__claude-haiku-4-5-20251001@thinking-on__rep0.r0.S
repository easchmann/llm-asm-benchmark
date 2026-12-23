.globl jacobi1d

jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    
    # Check if tsteps <= 0 or n < 3
    cmp $0, %rdi
    jle .done
    cmp $3, %rsi
    jl .done
    
    push %rbx
    push %r12
    push %r13
    
    # r12 = tsteps, r13 = n, rbx = A, rcx = B
    # r10 = n-1 (loop bound), r9 = loop counter
    # r8 = time step counter
    
    mov %rdi, %r12      # tsteps
    mov %rsi, %r13      # n
    mov %rdx, %rbx      # A
    lea -1(%r13), %r10  # r10 = n-1 (upper loop bound)
    
    xor %r8, %r8        # time step counter = 0
    
.time_loop:
    cmp %r12, %r8
    jge .done_time_loop
    
    # Phase 1: Update B from A
    mov $1, %r9         # i = 1
    
.b_loop:
    cmp %r10, %r9
    jge .b_loop_end
    
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movsd -8(%rbx, %r9, 8), %xmm0   # A[i-1]
    movsd (%rbx, %r9, 8), %xmm1     # A[i]
    movsd 8(%rbx, %r9, 8), %xmm2    # A[i+1]
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    movsd .divisor(%rip), %xmm3
    divsd %xmm3, %xmm0
    
    movsd %xmm0, (%rcx, %r9, 8)
    
    inc %r9
    jmp .b_loop
    
.b_loop_end:
    
    # Phase 2: Update A from B
    mov $1, %r9         # i = 1
    
.a_loop:
    cmp %r10, %r9
    jge .a_loop_end
    
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movsd -8(%rcx, %r9, 8), %xmm0   # B[i-1]
    movsd (%rcx, %r9, 8), %xmm1     # B[i]
    movsd 8(%rcx, %r9, 8), %xmm2    # B[i+1]
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    movsd .divisor(%rip), %xmm3
    divsd %xmm3, %xmm0
    
    movsd %xmm0, (%rbx, %r9, 8)
    
    inc %r9
    jmp .a_loop
    
.a_loop_end:
    
    inc %r8
    jmp .time_loop
    
.done_time_loop:
    pop %r13
    pop %r12
    pop %rbx
    
.done:
    ret

.data
.divisor: .double 3.0
