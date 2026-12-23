    .text
    .globl jacobi2d

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load parameters
    movq    %rdi, %rbp          # rbp = tsteps
    movq    %rsi, %rbx          # rbx = n
    movq    %rdx, %r13          # r13 = A base pointer
    movq    %rcx, %r14          # r14 = B base pointer

    # Check if n >= 3, otherwise skip all loops
    cmpq    $3, %rbx
    jl      .Ldone

    # Compute row stride = n * 8 bytes
    movq    %rbx, %r12
    shlq    $3, %r12            # r12 = n * 8 (stride)

    # Constant 0.2 for scalar operations
    movsd   .Lconst02(%rip), %xmm15   # xmm15 = 0.2 for scalar

    # Constant 0.2 broadcast for vector operations
    vbroadcastsd .Lconst02(%rip), %ymm14   # ymm14 = 0.2 for vector

    # Outer loop over tsteps
.Ltloop:
    # Save B pointer and A pointer for current sweep
    movq    %r13, %rdx          # rdx = A
    movq    %r14, %rcx          # rcx = B

    # Start Sweep 1: B = f(A)
    # Row i = 1 to n-2 => n-2 rows
    movq    $1, %r8             # row index i = 1
    leaq    -2(%rbx), %r15      # r15 = n-2 = number of interior rows
    
.Lsweep1_rows:
    # Compute base pointers for row i (1-based)
    movq    %r8, %rax
    imulq   %r12, %rax          # rax = i * stride
    leaq    (%rdx,%rax), %r9    # r9 = A + i*stride (row i of A)
    leaq    (%rcx,%rax), %r10   # r10 = B + i*stride (row i of B)

    # Compute up and down row pointers
    movq    %r9, %r11
    subq    %r12, %r11          # r11 = A + (i-1)*stride (up row)
    movq    %r9, %rsi           # rsi = A + i*stride (current row) - will use for down
    addq    %r12, %rsi          # rsi = A + (i+1)*stride (down row)

    # Now do column loop for this row
    # Column j = 1 to n-2, vectorized by 4
    movq    $1, %rdi            # column index j = 1 (use rdi as counter)
    leaq    -2(%rbx), %rax      # n-2 max column index
    cmpq    %rax, %rdi
    jg      .Ldone_cols1

    # Vector loop for columns 1 to n-2, step 4
.Lsweep1_vec:
    # Check if there are at least 4 columns left
    leaq    -2(%rbx), %rax      # n-2
    subq    %rdi, %rax          # (n-2) - j
    cmpq    $3, %rax
    jl      .Lsweep1_scalar

    # Load 4 doubles from current A row (j..j+3)
    vmovupd (%r9,%rdi,8), %ymm0     # A[i][j..j+3]
    # Load up neighbors
    vmovupd (%r11,%rdi,8), %ymm1    # A[i-1][j..j+3]
    # Load down neighbors
    vmovupd (%rsi,%rdi,8), %ymm2    # A[i+1][j..j+3]
    # Load left neighbors (j-1..j+2)  - need A[i][j-1..j+2]
    movq    %rdi, %rax
    decq    %rax
    vmovupd (%r9,%rax,8), %ymm3     # A[i][j-1..j+2]
    # Load right neighbors (j+1..j+4)
    leaq    1(%rdi), %rax
    vmovupd (%r9,%rax,8), %ymm4     # A[i][j+1..j+4]

    # Sum all five vectors
    vaddpd  %ymm0, %ymm1, %ymm5    # ymm5 = curr + up
    vaddpd  %ymm2, %ymm5, %ymm5    # + down
    vaddpd  %ymm3, %ymm5, %ymm5    # + left
    vaddpd  %ymm4, %ymm5, %ymm5    # + right

    # Multiply by 0.2
    vmulpd  %ymm14, %ymm5, %ymm5

    # Store to B
    vmovupd %ymm5, (%r10,%rdi,8)   # B[i][j..j+3]

    # Advance column index by 4
    addq    $4, %rdi
    jmp     .Lsweep1_vec

.Lsweep1_scalar:
    # Handle remaining columns one at a time
.Lsweep1_scalar_loop:
    leaq    -2(%rbx), %rax      # n-2
    cmpq    %rax, %rdi
    jg      .Ldone_cols1

    # Scalar computation
    movsd   (%r9,%rdi,8), %xmm0    # A[i][j]
    movsd   (%r11,%rdi,8), %xmm1   # A[i-1][j]
    addsd   %xmm1, %xmm0
    movsd   (%rsi,%rdi,8), %xmm1   # A[i+1][j]
    addsd   %xmm1, %xmm0
    movq    %rdi, %rax
    decq    %rax
    movsd   (%r9,%rax,8), %xmm1    # A[i][j-1]
    addsd   %xmm1, %xmm0
    leaq    1(%rdi), %rax
    movsd   (%r9,%rax,8), %xmm1    # A[i][j+1]
    addsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0          # * 0.2
    movsd   %xmm0, (%r10,%rdi,8)   # B[i][j]

    incq    %rdi
    jmp     .Lsweep1_scalar_loop

.Ldone_cols1:
    # Next row
    incq    %r8
    decq    %r15
    jnz     .Lsweep1_rows

    # Now Sweep 2: A = f(B)
    # Similar but swap A and B
    movq    %r14, %rdx          # rdx = B (source)
    movq    %r13, %rcx          # rcx = A (dest)

    # Row loop
    movq    $1, %r8             # row i = 1
    leaq    -2(%rbx), %r15      # n-2

.Lsweep2_rows:
    movq    %r8, %rax
    imulq   %r12, %rax          # i*stride
    movq    %rdx, %r9
    addq    %rax, %r9           # r9 = B current row (source)
    movq    %rcx, %r10
    addq    %rax, %r10          # r10 = A current row (dest)
    movq    %r9, %r11
    subq    %r12, %r11          # r11 = B up row
    movq    %r9, %rsi
    addq    %r12, %rsi          # rsi = B down row

    # Column loop
    movq    $1, %rdi            # j = 1
    leaq    -2(%rbx), %rax
    cmpq    %rax, %rdi
    jg      .Ldone_cols2

.Lsweep2_vec:
    leaq    -2(%rbx), %rax
    subq    %rdi, %rax
    cmpq    $3, %rax
    jl      .Lsweep2_scalar

    vmovupd (%r9,%rdi,8), %ymm0     # B[i][j..j+3]
    vmovupd (%r11,%rdi,8), %ymm1    # B[i-1][j..j+3]
    vmovupd (%rsi,%rdi,8), %ymm2    # B[i+1][j..j+3]
    movq    %rdi, %rax
    decq    %rax
    vmovupd (%r9,%rax,8), %ymm3     # B[i][j-1..j+2]
    leaq    1(%rdi), %rax
    vmovupd (%r9,%rax,8), %ymm4     # B[i][j+1..j+4]

    vaddpd  %ymm0, %ymm1, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm14, %ymm5, %ymm5
    vmovupd %ymm5, (%r10,%rdi,8)   # A[i][j..j+3]

    addq    $4, %rdi
    jmp     .Lsweep2_vec

.Lsweep2_scalar:
.Lsweep2_scalar_loop:
    leaq    -2(%rbx), %rax
    cmpq    %rax, %rdi
    jg      .Ldone_cols2

    movsd   (%r9,%rdi,8), %xmm0    # B[i][j]
    movsd   (%r11,%rdi,8), %xmm1   # B[i-1][j]
    addsd   %xmm1, %xmm0
    movsd   (%rsi,%rdi,8), %xmm1   # B[i+1][j]
    addsd   %xmm1, %xmm0
    movq    %rdi, %rax
    decq    %rax
    movsd   (%r9,%rax,8), %xmm1    # B[i][j-1]
    addsd   %xmm1, %xmm0
    leaq    1(%rdi), %rax
    movsd   (%r9,%rax,8), %xmm1    # B[i][j+1]
    addsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0          # * 0.2
    movsd   %xmm0, (%r10,%rdi,8)   # A[i][j]

    incq    %rdi
    jmp     .Lsweep2_scalar_loop

.Ldone_cols2:
    incq    %r8
    decq    %r15
    jnz     .Lsweep2_rows

    # End of one tstep
    decq    %rbp
    jnz     .Ltloop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lconst02:
    .double 0.2
