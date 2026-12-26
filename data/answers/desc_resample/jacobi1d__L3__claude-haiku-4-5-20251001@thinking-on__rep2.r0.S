.text
.globl jacobi1d
jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A pointer
    # rcx = B pointer
    
    cmp $0, %rdi
    jle .jacobi1d_done
    
    push %rbx
    push %r12
    push %r13
    
    mov %rdx, %r12          # r12 = A
    mov %rcx, %r13          # r13 = B
    mov %rsi, %r8           # r8 = n
    mov %rdi, %r9           # r9 = tsteps
    
    movsd .inv3(%rip), %xmm15   # xmm15 = 1/3
    
    lea -1(%r8), %r10       # r10 = n-1 for loop condition
    
.jacobi1d_time_loop:
    # Update B[1..n-2] using A
    mov $1, %rax            # i = 1
    
.jacobi1d_b_update_loop:
    cmp %r10, %rax
    jge .jacobi1d_b_update_done
    
    lea 0(%r12,%rax,8), %rbx    # rbx = &A[i]
    
    movsd -8(%rbx), %xmm0       # xmm0 = A[i-1]
    movsd 0(%rbx), %xmm1        # xmm1 = A[i]
    movsd 8(%rbx), %xmm2        # xmm2 = A[i+1]
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm15, %xmm0         # multiply by 1/3
    
    lea 0(%r13,%rax,8), %rbx    # rbx = &B[i]
    movsd %xmm0, (%rbx)
    
    inc %rax
    jmp .jacobi1d_b_update_loop
    
.jacobi1d_b_update_done:
    # Update A[1..n-2] using B
    mov $1, %rax            # i = 1
    
.jacobi1d_a_update_loop:
    cmp %r10, %rax
    jge .jacobi1d_a_update_done
    
    lea 0(%r13,%rax,8), %rbx    # rbx = &B[i]
    
    movsd -8(%rbx), %xmm0       # xmm0 = B[i-1]
    movsd 0(%rbx), %xmm1        # xmm1 = B[i]
    movsd 8(%rbx), %xmm2        # xmm2 = B[i+1]
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm15, %xmm0         # multiply by 1/3
    
    lea 0(%r12,%rax,8), %rbx    # rbx = &A[i]
    movsd %xmm0, (%rbx)
    
    inc %rax
    jmp .jacobi1d_a_update_loop
    
.jacobi1d_a_update_done:
    dec %r9
    jnz .jacobi1d_time_loop
    
    pop %r13
    pop %r12
    pop %rbx
    
.jacobi1d_done:
    ret

.data
.inv3:
    .double 0.3333333333333333
