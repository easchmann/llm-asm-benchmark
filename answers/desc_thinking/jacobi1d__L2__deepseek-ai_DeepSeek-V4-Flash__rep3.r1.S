.globl jacobi1d
.text

// void jacobi1d(long tsteps, long n, double *A, double *B)
// rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    push %rbx
    push %r12
    push %r13
    push %r14
    
    mov %rdi, %r12           // r12 = tsteps
    mov %rsi, %r13           // r13 = n
    mov %rdx, %r14           // r14 = A
    mov %rcx, %rbx           // rbx = B
    
    // Load constant 3.0
    movsd .Lthree(%rip), %xmm2
    
    // Loop over tsteps
    xor %r8, %r8             // step counter
.Lstep_loop:
    cmp %r12, %r8
    jge .Ldone
    
    // First pass: B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1..n-2
    mov $1, %rax             // i = 1
.Lfirst_loop:
    lea -1(%r13), %r9        // r9 = n-1
    cmp %r9, %rax
    jge .Lfirst_done
    // Load A[i-1], A[i], A[i+1]
    movsd -8(%r14,%rax,8), %xmm0
    addsd (%r14,%rax,8), %xmm0
    addsd 8(%r14,%rax,8), %xmm0
    divsd %xmm2, %xmm0
    movsd %xmm0, (%rbx,%rax,8)   // B[i]
    inc %rax
    jmp .Lfirst_loop
    
.Lfirst_done:
    // Second pass: A[i] = (B[i-1]+B[i]+B[i+1])/3 for i=1..n-2
    mov $1, %rax
.Lsecond_loop:
    lea -1(%r13), %r9        // r9 = n-1
    cmp %r9, %rax
    jge .Lstep_done
    movsd -8(%rbx,%rax,8), %xmm0
    addsd (%rbx,%rax,8), %xmm0
    addsd 8(%rbx,%rax,8), %xmm0
    divsd %xmm2, %xmm0
    movsd %xmm0, (%r14,%rax,8)   // A[i]
    inc %rax
    jmp .Lsecond_loop
    
.Lstep_done:
    inc %r8
    jmp .Lstep_loop
    
.Ldone:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.align 8
.Lthree:
    .double 3.0
