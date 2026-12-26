.globl jacobi1d
jacobi1d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12            # r12 = tsteps
    movq %rsi, %r13            # r13 = n
    movq %rdx, %r14            # r14 = A
    movq %rcx, %rbx            # rbx = B
    
    movq %r13, %r15
    subq $2, %r15              # r15 = n - 2
    
    # Load constant 1/3
    movsd one_third(%rip), %xmm7
    
    xorq %r8, %r8              # r8 = step counter
    
time_step_loop:
    cmpq %r12, %r8
    jge done
    
    # Update B: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2
    movq $1, %r9
    
update_B_loop:
    cmpq %r15, %r9
    jg update_A
    
    # Compute index in bytes: rax = i * 8
    movq %r9, %rax
    salq $3, %rax
    
    # Load A[i-1], A[i], A[i+1] and sum
    movsd -8(%r14, %rax), %xmm0
    addsd (%r14, %rax), %xmm0
    addsd 8(%r14, %rax), %xmm0
    
    # Multiply by 1/3
    mulsd %xmm7, %xmm0
    
    # Store B[i]
    movsd %xmm0, (%rbx, %rax)
    
    incq %r9
    jmp update_B_loop
    
update_A:
    # Update A: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2
    movq $1, %r9
    
update_A_loop:
    cmpq %r15, %r9
    jg next_step
    
    # Compute index in bytes: rax = i * 8
    movq %r9, %rax
    salq $3, %rax
    
    # Load B[i-1], B[i], B[i+1] and sum
    movsd -8(%rbx, %rax), %xmm0
    addsd (%rbx, %rax), %xmm0
    addsd 8(%rbx, %rax), %xmm0
    
    # Multiply by 1/3
    mulsd %xmm7, %xmm0
    
    # Store A[i]
    movsd %xmm0, (%r14, %rax)
    
    incq %r9
    jmp update_A_loop
    
next_step:
    incq %r8
    jmp time_step_loop
    
done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.align 8
one_third: .double 0.3333333333333333
