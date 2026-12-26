.globl jacobi1d
.text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
# A and B have n elements, interior elements 1 to n-2 are updated

jacobi1d:
    # Save callee-saved registers we use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    
    # Save arguments
    movq %rdi, %rbx        # tsteps
    movq %rsi, %rbp        # n
    movq %rdx, %r12        # A
    movq %rcx, %r13        # B
    
    # n_iters = n - 2 (number of interior elements)
    movq %rbp, %r14
    subq $2, %r14
    
    # Prepare divisor 3.0 in xmm3
    movq $3, %rax
    cvtsi2sdq %rax, %xmm3
    
    # Outer loop over tsteps
.Louter:
    movq $1, %r15          # index i, start at 1 (interior start)
    
    # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i=1..n-2
.LB_loop:
    # Load A[i-1], A[i], A[i+1]
    movq %r15, %rax
    decq %rax              # i-1
    movsd (%r12,%rax,8), %xmm0
    movsd (%r12,%r15,8), %xmm1
    leaq 1(%r15), %rax     # i+1
    movsd (%r12,%rax,8), %xmm2
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm3, %xmm0
    movsd %xmm0, (%r13,%r15,8)
    
    incq %r15
    cmpq %r14, %r15
    jle .LB_loop           # loop while i <= n-2
    
    # Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i=1..n-2
    movq $1, %r15
.LA_loop:
    movq %r15, %rax
    decq %rax
    movsd (%r13,%rax,8), %xmm0
    movsd (%r13,%r15,8), %xmm1
    leaq 1(%r15), %rax
    movsd (%r13,%rax,8), %xmm2
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm3, %xmm0
    movsd %xmm0, (%r12,%r15,8)
    
    incq %r15
    cmpq %r14, %r15
    jle .LA_loop
    
    decq %rbx
    jnz .Louter
    
    # Restore callee-saved registers
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size jacobi1d, .-jacobi1d
