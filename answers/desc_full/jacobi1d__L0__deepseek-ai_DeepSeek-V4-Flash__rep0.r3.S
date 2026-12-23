    .text
    .globl jacobi1d

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    # Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    
    # rbx = n-1 (last index)
    lea -1(%rsi), %rbx
    
    # r14 = t counter
    xor %r14, %r14
    
    # Load 1/3 constant
    movsd .L_third(%rip), %xmm15
    
.L_time_loop:
    # --- Update B from A: B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1 to n-2 ---
    mov $1, %r12    # i = 1
    
.L_B_loop:
    cmp %rbx, %r12
    jge .L_B_done   # if i >= n-1, done (note: n-1 is the last index)
    
    # Load A[i-1], A[i], A[i+1]
    movsd -8(%rdx, %r12, 8), %xmm0
    movsd (%rdx, %r12, 8), %xmm1
    movsd 8(%rdx, %r12, 8), %xmm2
    
    # Sum and divide by 3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm15, %xmm0
    
    # Store to B[i]
    movsd %xmm0, (%rcx, %r12, 8)
    
    inc %r12
    jmp .L_B_loop
    
.L_B_done:
    
    # --- Update A from B: A[i] = (B[i-1]+B[i]+B[i+1])/3 for i=1 to n-2 ---
    mov $1, %r12    # i = 1
    
.L_A_loop:
    cmp %rbx, %r12
    jge .L_A_done
    
    # Load B[i-1], B[i], B[i+1]
    movsd -8(%rcx, %r12, 8), %xmm0
    movsd (%rcx, %r12, 8), %xmm1
    movsd 8(%rcx, %r12, 8), %xmm2
    
    # Sum and divide by 3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm15, %xmm0
    
    # Store to A[i]
    movsd %xmm0, (%rdx, %r12, 8)
    
    inc %r12
    jmp .L_A_loop
    
.L_A_done:
    
    inc %r14
    cmp %rdi, %r14
    jl .L_time_loop
    
    # Restore callee-saved registers
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .section .rodata
    .align 8
.L_third:
    .double 0.33333333333333333333
