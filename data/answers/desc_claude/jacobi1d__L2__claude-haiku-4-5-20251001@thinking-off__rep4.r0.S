.section .text
.globl jacobi1d

jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps <= 0
    cmp $0, %rdi
    jle .done
    
    # Check if n < 3
    cmp $3, %rsi
    jl .done
    
    # Save non-volatile registers
    push %rbx
    push %r12
    push %r13
    
    mov %rdi, %r12          # r12 = tsteps
    mov %rsi, %r13          # r13 = n
    
.tstep_loop:
    # Each timestep: B = jacobi(A), then A = jacobi(B)
    
    # First phase: compute B from A
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i in 1..n-2
    mov $1, %rbx            # rbx = i (loop counter)
    
.compute_B_loop:
    cmp %r13, %rbx
    jge .compute_B_done
    cmp %r13, %rbx
    jge .compute_B_done
    
    # Check if i <= n-2
    mov %r13, %rax
    sub $2, %rax
    cmp %rax, %rbx
    jg .compute_B_done
    
    # Load A[i-1], A[i], A[i+1]
    mov %rbx, %rax
    sub $1, %rax
    movsd (%rdx, %rax, 8), %xmm0   # A[i-1]
    
    movsd (%rdx, %rbx, 8), %xmm1   # A[i]
    addsd %xmm1, %xmm0
    
    mov %rbx, %rax
    add $1, %rax
    movsd (%rdx, %rax, 8), %xmm1   # A[i+1]
    addsd %xmm1, %xmm0
    
    # Divide by 3
    movsd .LC0(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store in B[i]
    movsd %xmm0, (%rcx, %rbx, 8)
    
    inc %rbx
    jmp .compute_B_loop
    
.compute_B_done:
    # Second phase: compute A from B
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i in 1..n-2
    mov $1, %rbx            # rbx = i (loop counter)
    
.compute_A_loop:
    cmp %r13, %rbx
    jge .compute_A_done
    
    # Check if i <= n-2
    mov %r13, %rax
    sub $2, %rax
    cmp %rax, %rbx
    jg .compute_A_done
    
    # Load B[i-1], B[i], B[i+1]
    mov %rbx, %rax
    sub $1, %rax
    movsd (%rcx, %rax, 8), %xmm0   # B[i-1]
    
    movsd (%rcx, %rbx, 8), %xmm1   # B[i]
    addsd %xmm1, %xmm0
    
    mov %rbx, %rax
    add $1, %rax
    movsd (%rcx, %rax, 8), %xmm1   # B[i+1]
    addsd %xmm1, %xmm0
    
    # Divide by 3
    movsd .LC0(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Store in A[i]
    movsd %xmm0, (%rdx, %rbx, 8)
    
    inc %rbx
    jmp .compute_A_loop
    
.compute_A_done:
    # Decrement timestep counter
    dec %r12
    cmp $0, %r12
    jg .tstep_loop
    
    # Restore non-volatile registers
    pop %r13
    pop %r12
    pop %rbx
    
.done:
    ret

.section .rodata
.LC0:
    .double 3.0
