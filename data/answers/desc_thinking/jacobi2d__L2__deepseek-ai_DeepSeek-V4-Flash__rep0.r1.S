.globl jacobi2d
.text

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r16
    
    # Check parameters
    cmpq $3, %rsi
    jl  .Ldone
    cmpq $0, %rdi
    jle .Ldone
    
    # Calculate row stride in bytes: n * 8
    leaq (,%rsi,8), %r12        # r12 = n * 8 (row stride)
    
    # Number of interior rows/cols = n - 2
    movq %rsi, %r13
    subq $2, %r13               # n-2
    
    # Set up loop counters
    movq %rdi, %r15             # tstep counter
    
    # Constant 0.2 in xmm15
    movsd .Lf20(%rip), %xmm15
    
.Ltstep:
    # First phase: compute B from A
    movq $1, %r8               # i = 1 (row index)
    
.Lrow_AB:
    # Compute base offset for row i: i * n * 8
    movq %r8, %r9
    imulq %r12, %r9             # i * row_stride
    leaq (%rdx,%r9), %r10       # A + i*row_stride
    leaq (%rcx,%r9), %r11       # B + i*row_stride
    
    # Process interior columns j = 1 to n-2
    movq $1, %r9               # j = 1
    
.Lcol_AB:
    # Load A[i][j-1], A[i][j], A[i][j+1] from row i
    movsd -8(%r10,%r9,8), %xmm0  # A[i][j-1]
    movsd (%r10,%r9,8), %xmm1    # A[i][j]
    movsd 8(%r10,%r9,8), %xmm2   # A[i][j+1]
    
    # Load A[i-1][j] and A[i+1][j]
    movsd -1(%r10,%r9,8), %xmm3  # wrong offset, fix below
    # Actually need to use row stride for -1/+1 rows
    movq %r10, %rax
    subq %r12, %rax              # A + (i-1)*row_stride
    movsd (%rax,%r9,8), %xmm3    # A[i-1][j]
    
    movq %r10, %rax
    addq %r12, %rax              # A + (i+1)*row_stride
    movsd (%rax,%r9,8), %xmm4    # A[i+1][j]
    
    # Compute sum: A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j]
    addsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    
    # Multiply by 0.2
    mulsd %xmm15, %xmm1
    
    # Store to B[i][j]
    movsd %xmm1, (%r11,%r9,8)
    
    incq %r9
    cmpq %r13, %r9
    jl  .Lcol_AB   # j < n-2 (since j runs 1..n-2, need j <= n-3 for inner)
    # Actually need j < n-1 (since n-2 is last interior index)
    cmpq %rsi, %r9
    jl  .Lcol_AB   # j < n (but j stops at n-1)
    
    incq %r8
    cmpq %r13, %r8
    jl  .Lrow_AB   # i < n-1 (since n-2 is last interior row)
    
    # Second phase: compute A from B
    movq $1, %r8               # i = 1
    
.Lrow_BA:
    # Compute base offset for row i
    movq %r8, %r9
    imulq %r12, %r9
    leaq (%rcx,%r9), %r10       # B + i*row_stride
    leaq (%rdx,%r9), %r11       # A + i*row_stride
    
    movq $1, %r9               # j = 1
    
.Lcol_BA:
    # Load B[i][j-1], B[i][j], B[i][j+1]
    movsd -8(%r10,%r9,8), %xmm0
    movsd (%r10,%r9,8), %xmm1
    movsd 8(%r10,%r9,8), %xmm2
    
    # Load B[i-1][j] and B[i+1][j]
    movq %r10, %rax
    subq %r12, %rax
    movsd (%rax,%r9,8), %xmm3
    
    movq %r10, %rax
    addq %r12, %rax
    movsd (%rax,%r9,8), %xmm4
    
    # Compute sum
    addsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    
    mulsd %xmm15, %xmm1
    
    # Store to A[i][j]
    movsd %xmm1, (%r11,%r9,8)
    
    incq %r9
    cmpq %rsi, %r9
    jl  .Lcol_BA   # j < n
    
    incq %r8
    cmpq %r13, %r8
    jl  .Lrow_BA   # i < n-1
    
    # Decrement tsteps
    decq %r15
    jnz .Ltstep
    
.Ldone:
    popq %r16
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.Lf20:
    .double 0.2
