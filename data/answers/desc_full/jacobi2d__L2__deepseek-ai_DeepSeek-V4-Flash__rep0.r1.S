# jacobi2d.S - Vectorized x86-64 implementation of 5-point Jacobi stencil
# void jacobi2d(long tsteps, long n, double *A, double *B)
# SysV calling convention: rdi=tsteps, rsi=n, rdx=A, rcx=B

    .text
    .globl jacobi2d
    .type jacobi2d, @function

# Vector constant 0.2 (double)
    .section .rodata
    .align 32
point_two:
    .double 0.2, 0.2, 0.2, 0.2

    .text

jacobi2d:
    pushq %rbp
    movq %rsp, %rbp
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Load arguments
    movq %rdi, %r12          # tsteps
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B
    
    # Load 0.2 constant into ymm15
    vmovapd point_two(%rip), %ymm15
    
    # Compute n-2 (interior size)
    movq %r13, %rcx
    subq $2, %rcx            # interior_size = n-2
    
    # Compute row stride in bytes: n * 8
    movq %r13, %rax
    shlq $3, %rax            # stride = n*8
    
    # Save stride for later use
    movq %rax, -8(%rbp)
    
    # Loop over tsteps
    movq $0, %r11            # tstep counter
tstep_loop:
    cmpq %r12, %r11
    jge done_tsteps
    
    # First pass: compute B from A (vectorized, 4 doubles at a time)
    movq $1, %r8             # i = 1
row_loop_B:
    cmpq %rcx, %r8
    jg end_rows_B
    
    # Compute row offsets for A
    movq %r8, %rax
    imulq %r13, %rax         # i*n
    shlq $3, %rax            # *8 for bytes
    addq %r14, %rax          # &A[i][0]
    
    movq %r8, %rbx
    incq %rbx                # i+1
    imulq %r13, %rbx
    shlq $3, %rbx
    addq %r14, %rbx          # &A[i+1][0]
    
    movq %r8, %rdx
    decq %rdx                # i-1
    imulq %r13, %rdx
    shlq $3, %rdx
    addq %r14, %rdx          # &A[i-1][0]
    
    # Compute B row offset
    movq %r8, %rsi
    imulq %r13, %rsi
    shlq $3, %rsi
    addq %r15, %rsi          # &B[i][0]
    
    # Process columns in chunks of 4
    movq $1, %r9             # j = 1
col_loop_B:
    cmpq %rcx, %r9
    jg end_cols_B
    
    # Check if we can process 4 elements
    movq %rcx, %r10
    subq %r9, %r10           # remaining = n-2 - j
    cmpq $3, %r10
    jl scalar_B              # if less than 3 remaining, go scalar
    
    # Process 4 elements starting at column j
    # Load A[i][j-1..j+2]
    leaq -8(%rax,%r9,8), %r10
    vmovupd (%r10), %ymm0    # A[i][j-1..j+2]
    
    # Load A[i][j..j+3]
    vmovupd (%rax,%r9,8), %ymm1
    
    # Load A[i][j+1..j+4]
    leaq 8(%rax,%r9,8), %r10
    vmovupd (%r10), %ymm2
    
    # Load A[i+1][j..j+3]
    vmovupd (%rbx,%r9,8), %ymm3
    
    # Load A[i-1][j..j+3]
    vmovupd (%rdx,%r9,8), %ymm4
    
    # Sum all five
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    
    # Multiply by 0.2
    vmulpd %ymm15, %ymm0, %ymm0
    
    # Store to B
    vmovupd %ymm0, (%rsi,%r9,8)
    
    addq $4, %r9
    jmp col_loop_B
    
scalar_B:
    # Process one element scalar (for remaining 1-3 elements)
    cmpq %rcx, %r9
    jg end_cols_B
    
    # Compute B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    movq %r9, %r10
    shlq $3, %r10            # j*8
    
    # Load A[i][j-1]
    leaq -8(%rax,%r10), %rdi
    vmovsd (%rdi), %xmm0
    
    # Add A[i][j]
    vaddsd (%rax,%r10), %xmm0, %xmm0
    
    # Add A[i][j+1]
    leaq 8(%rax,%r10), %rdi
    vaddsd (%rdi), %xmm0, %xmm0
    
    # Add A[i+1][j]
    vaddsd (%rbx,%r10), %xmm0, %xmm0
    
    # Add A[i-1][j]
    vaddsd (%rdx,%r10), %xmm0, %xmm0
    
    # Multiply by 0.2
    vmulsd %xmm15, %xmm0, %xmm0
    
    # Store to B
    vmovsd %xmm0, (%rsi,%r10)
    
    incq %r9
    jmp scalar_B
    
end_cols_B:
    incq %r8
    jmp row_loop_B
end_rows_B:
    
    # Second pass: compute A from B (vectorized)
    movq $1, %r8             # i = 1
row_loop_A:
    cmpq %rcx, %r8
    jg end_rows_A
    
    # Compute row offsets for B
    movq %r8, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %r15, %rax          # &B[i][0]
    
    movq %r8, %rbx
    incq %rbx                # i+1
    imulq %r13, %rbx
    shlq $3, %rbx
    addq %r15, %rbx          # &B[i+1][0]
    
    movq %r8, %rdx
    decq %rdx                # i-1
    imulq %r13, %rdx
    shlq $3, %rdx
    addq %r15, %rdx          # &B[i-1][0]
    
    # Compute A row offset
    movq %r8, %rsi
    imulq %r13, %rsi
    shlq $3, %rsi
    addq %r14, %rsi          # &A[i][0]
    
    # Process columns in chunks of 4
    movq $1, %r9             # j = 1
col_loop_A:
    cmpq %rcx, %r9
    jg end_cols_A
    
    # Check if we can process 4 elements
    movq %rcx, %r10
    subq %r9, %r10           # remaining = n-2 - j
    cmpq $3, %r10
    jl scalar_A              # if less than 3 remaining, go scalar
    
    # Process 4 elements starting at column j
    # Load B[i][j-1..j+2]
    leaq -8(%rax,%r9,8), %r10
    vmovupd (%r10), %ymm0    # B[i][j-1..j+2]
    
    # Load B[i][j..j+3]
    vmovupd (%rax,%r9,8), %ymm1
    
    # Load B[i][j+1..j+4]
    leaq 8(%rax,%r9,8), %r10
    vmovupd (%r10), %ymm2
    
    # Load B[i+1][j..j+3]
    vmovupd (%rbx,%r9,8), %ymm3
    
    # Load B[i-1][j..j+3]
    vmovupd (%rdx,%r9,8), %ymm4
    
    # Sum all five
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    
    # Multiply by 0.2
    vmulpd %ymm15, %ymm0, %ymm0
    
    # Store to A
    vmovupd %ymm0, (%rsi,%r9,8)
    
    addq $4, %r9
    jmp col_loop_A
    
scalar_A:
    # Process one element scalar
    cmpq %rcx, %r9
    jg end_cols_A
    
    # Compute A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    movq %r9, %r10
    shlq $3, %r10            # j*8
    
    # Load B[i][j-1]
    leaq -8(%rax,%r10), %rdi
    vmovsd (%rdi), %xmm0
    
    # Add B[i][j]
    vaddsd (%rax,%r10), %xmm0, %xmm0
    
    # Add B[i][j+1]
    leaq 8(%rax,%r10), %rdi
    vaddsd (%rdi), %xmm0, %xmm0
    
    # Add B[i+1][j]
    vaddsd (%rbx,%r10), %xmm0, %xmm0
    
    # Add B[i-1][j]
    vaddsd (%rdx,%r10), %xmm0, %xmm0
    
    # Multiply by 0.2
    vmulsd %xmm15, %xmm0, %xmm0
    
    # Store to A
    vmovsd %xmm0, (%rsi,%r10)
    
    incq %r9
    jmp scalar_A
    
end_cols_A:
    incq %r8
    jmp row_loop_A
end_rows_A:
    
    incq %r11
    jmp tstep_loop
done_tsteps:
    
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    movq %rbp, %rsp
    popq %rbp
    ret

    .size jacobi2d, .-jacobi2d
