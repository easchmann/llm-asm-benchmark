.globl jacobi1d
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    push %rbp
    push %rbx
    push %r12
    push %r13
    
    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %r13      # r13 = n
    mov %r13, %rbp
    dec %rbp             # rbp = n - 1
    
.tstep_loop:
    test %r12, %r12
    jz .done
    dec %r12
    
    # First inner loop: for i from 1 to n-2
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    mov $1, %rbx
.first_loop:
    cmp %rbp, %rbx
    jge .first_loop_end
    
    # Load A[i-1], A[i], A[i+1]
    movsd -8(%rdx, %rbx, 8), %xmm0
    movsd (%rdx, %rbx, 8), %xmm1
    movsd 8(%rdx, %rbx, 8), %xmm2
    
    # Sum the three values
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3
    divsd .LC0(%rip), %xmm0
    
    # Store B[i]
    movsd %xmm0, (%rcx, %rbx, 8)
    
    inc %rbx
    jmp .first_loop
    
.first_loop_end:
    
    # Second inner loop: for i from 1 to n-2
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    mov $1, %rbx
.second_loop:
    cmp %rbp, %rbx
    jge .second_loop_end
    
    # Load B[i-1], B[i], B[i+1]
    movsd -8(%rcx, %rbx, 8), %xmm0
    movsd (%rcx, %rbx, 8), %xmm1
    movsd 8(%rcx, %rbx, 8), %xmm2
    
    # Sum the three values
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3
    divsd .LC0(%rip), %xmm0
    
    # Store A[i]
    movsd %xmm0, (%rdx, %rbx, 8)
    
    inc %rbx
    jmp .second_loop
    
.second_loop_end:
    
    jmp .tstep_loop
    
.done:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
    .align 8
.LC0:
    .double 3.0
