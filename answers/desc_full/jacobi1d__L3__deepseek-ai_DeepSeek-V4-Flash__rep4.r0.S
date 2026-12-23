    .text
    .globl jacobi1d

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Compute n-2 as a loop bound
    movq %rsi, %r10           # r10 = n
    subq $2, %r10             # r10 = n-2 (number of interior elements)
    
    # tsteps loop
    movq %rdi, %r11           # r11 = tsteps
    testq %r11, %r11
    jz .Ldone
    
.Ltstep_loop:
    # Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i=1..n-2
    # r8 = A+1, r9 = B+1 (start of interior)
    leaq 8(%rdx), %r8         # A+1
    leaq 8(%rcx), %r9         # B+1
    xorl %eax, %eax           # i = 0 (relative to interior start)
    
.Linner_B:
    cmpq %r10, %rax
    jge .Ldone_B
    
    # Load A[i-1], A[i], A[i+1]
    movsd -8(%r8,%rax,8), %xmm0
    addsd (%r8,%rax,8), %xmm0
    addsd 8(%r8,%rax,8), %xmm0
    # Divide by 3 using multiply by (1/3)
    movsd .Lone_third(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r9,%rax,8)
    
    incq %rax
    jmp .Linner_B
    
.Ldone_B:
    # Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i=1..n-2
    # r8 = B+1, r9 = A+1 (swap roles)
    leaq 8(%rcx), %r8         # B+1
    leaq 8(%rdx), %r9         # A+1
    xorl %eax, %eax           # i = 0
    
.Linner_A:
    cmpq %r10, %rax
    jge .Ldone_A
    
    movsd -8(%r8,%rax,8), %xmm0
    addsd (%r8,%rax,8), %xmm0
    addsd 8(%r8,%rax,8), %xmm0
    movsd .Lone_third(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r9,%rax,8)
    
    incq %rax
    jmp .Linner_A
    
.Ldone_A:
    decq %r11
    jnz .Ltstep_loop
    
.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.align 8
.Lone_third:
    .double 0.33333333333333333333
