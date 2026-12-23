    .text
    .globl  jacobi2d

    # Constant
    .section .rodata
.LC0:
    .double 0.2

    .text

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    
    # Save n and compute row_bytes = n*8
    movq    %rsi, %rbx          # rbx = n
    movq    %rbx, %r10           # r10 = n (will multiply by 8 later)
    shlq    $3, %r10            # r10 = n*8 (row bytes)
    
    # Load 0.2 constant
    movsd   .LC0(%rip), %xmm8
    vbroadcastsd %xmm8, %ymm12  # ymm12 = {0.2, 0.2, 0.2, 0.2}
    
    # Save pointers
    movq    %rdx, %r11          # r11 = A
    movq    %rcx, %r9           # r9  = B
    
    # Outer step loop
    movq    %rdi, %r14          # r14 = tsteps counter
.Lstep_loop:
    testq   %r14, %r14
    jz      .Ldone
    
    # Pass 1: A -> B
    # source = r11 (A), dest = r9 (B)
    movq    $1, %r12            # i = 1 (row index)
.Lrow_loop_AB:
    cmpq    %rbx, %r12          
    jge     .Lpass1_done        # i >= n, stop
    
    # Check if this is an interior row (i >= 1 and i < n-1)
    cmpq    $0, %r12
    jle     .Lrow_inc_AB        # i <= 0, skip (but i starts at 1)
    cmpq    %rbx, %r12
    jge     .Lrow_inc_AB        # i >= n, skip
    
    # Compute offset = i*n
    movq    %r12, %r13
    imulq   %rbx, %r13          # r13 = i*n
    
    # Set up row pointers for A
    movq    %r13, %rax
    shlq    $3, %rax            # offset * 8
    leaq    (%r11,%rax), %rsi   # rsi = &A[i][0]
    leaq    (%r9,%rax), %rdi    # rdi = &B[i][0]
    
    # For neighbor rows
    movq    %r13, %rax
    subq    %rbx, %rax          # (i-1)*n
    shlq    $3, %rax
    leaq    (%r11,%rax), %r8    # r8 = &A[i-1][0]
    
    movq    %r13, %rax
    addq    %rbx, %rax          # (i+1)*n
    shlq    $3, %rax
    leaq    (%r11,%rax), %rcx   # rcx = &A[i+1][0]
    
    # Column loop: j from 1 to n-2
    movq    $1, %rax            # j = 1
    movq    %rbx, %rdx
    subq    $1, %rdx            # rdx = n-1 (max valid j is n-2)
    
.Lcol_loop_AB:
    cmpq    %rdx, %rax
    jge     .Lrow_inc_AB        # if j >= n-1, done with row
    
    # Check if we can vectorize (n >= 5)
    cmpq    $4, %rbx
    jl      .Lscalar_AB
    
    # Vectorized: process 4 columns if possible
    movq    %rbx, %rcx
    subq    $3, %rcx            # max starting j for 4 elements
    cmpq    %rcx, %rax
    jg      .Lscalar_AB
    
    # Load A[i][j..j+3]
    vmovupd (%rsi,%rax,8), %ymm0
    # Load A[i][j-1..j+2] (left neighbor)
    vmovupd -8(%rsi,%rax,8), %ymm1
    # Load A[i][j+1..j+4] (right neighbor)
    vmovupd 8(%rsi,%rax,8), %ymm2
    # Load A[i-1][j..j+3]
    vmovupd (%r8,%rax,8), %ymm3
    # Load A[i+1][j..j+3]
    vmovupd (%rdx,%rax,8), %ymm4
    
    vaddpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm12, %ymm5, %ymm5
    
    # Store to B[i][j..j+3]
    vmovupd %ymm5, (%rdi,%rax,8)
    
    addq    $4, %rax
    jmp     .Lcol_loop_AB
    
.Lscalar_AB:
    # Scalar remainder
    cmpq    %rdx, %rax
    jge     .Lrow_inc_AB
    
    # Load individual elements
    movsd   (%rsi,%rax,8), %xmm0      # A[i][j]
    movsd   -8(%rsi,%rax,8), %xmm1    # A[i][j-1]
    movsd   8(%rsi,%rax,8), %xmm2     # A[i][j+1]
    movsd   (%r8,%rax,8), %xmm3       # A[i-1][j]
    movsd   (%rdx,%rax,8), %xmm4      # A[i+1][j]
    
    vaddsd  %xmm1, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5
    
    movsd   %xmm5, (%rdi,%rax,8)      # store to B[i][j]
    
    incq    %rax
    jmp     .Lscalar_AB
    
.Lrow_inc_AB:
    incq    %r12
    jmp     .Lrow_loop_AB
    
.Lpass1_done:
    # Pass 2: B -> A
    movq    $1, %r12            # i = 1
.Lrow_loop_BA:
    cmpq    %rbx, %r12
    jge     .Lpass2_done
    
    # Compute offset = i*n
    movq    %r12, %r13
    imulq   %rbx, %r13          # r13 = i*n
    
    # Set up row pointers for B (source)
    movq    %r13, %rax
    shlq    $3, %rax
    leaq    (%r9,%rax), %rsi    # rsi = &B[i][0]
    leaq    (%r11,%rax), %rdi   # rdi = &A[i][0]
    
    # For neighbor rows in B
    movq    %r13, %rax
    subq    %rbx, %rax          # (i-1)*n
    shlq    $3, %rax
    leaq    (%r9,%rax), %r8     # r8 = &B[i-1][0]
    
    movq    %r13, %rax
    addq    %rbx, %rax          # (i+1)*n
    shlq    $3, %rax
    leaq    (%r9,%rax), %rcx    # rcx = &B[i+1][0]
    
    # Column loop: j from 1 to n-2
    movq    $1, %rax            # j = 1
    movq    %rbx, %rdx
    subq    $1, %rdx            # rdx = n-1
    
.Lcol_loop_BA:
    cmpq    %rdx, %rax
    jge     .Lrow_inc_BA
    
    # Vectorized check
    cmpq    $4, %rbx
    jl      .Lscalar_BA
    
    movq    %rbx, %rcx
    subq    $3, %rcx
    cmpq    %rcx, %rax
    jg      .Lscalar_BA
    
    # Load B[i][j..j+3]
    vmovupd (%rsi,%rax,8), %ymm0
    # Load B[i][j-1..j+2]
    vmovupd -8(%rsi,%rax,8), %ymm1
    # Load B[i][j+1..j+4]
    vmovupd 8(%rsi,%rax,8), %ymm2
    # Load B[i-1][j..j+3]
    vmovupd (%r8,%rax,8), %ymm3
    # Load B[i+1][j..j+3]
    vmovupd (%rdx,%rax,8), %ymm4
    
    vaddpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm12, %ymm5, %ymm5
    
    # Store to A[i][j..j+3]
    vmovupd %ymm5, (%rdi,%rax,8)
    
    addq    $4, %rax
    jmp     .Lcol_loop_BA
    
.Lscalar_BA:
    cmpq    %rdx, %rax
    jge     .Lrow_inc_BA
    
    movsd   (%rsi,%rax,8), %xmm0      # B[i][j]
    movsd   -8(%rsi,%rax,8), %xmm1    # B[i][j-1]
    movsd   8(%rsi,%rax,8), %xmm2     # B[i][j+1]
    movsd   (%r8,%rax,8), %xmm3       # B[i-1][j]
    movsd   (%rdx,%rax,8), %xmm4      # B[i+1][j]
    
    vaddsd  %xmm1, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5
    
    movsd   %xmm5, (%rdi,%rax,8)      # store to A[i][j]
    
    incq    %rax
    jmp     .Lscalar_BA
    
.Lrow_inc_BA:
    incq    %r12
    jmp     .Lrow_loop_BA
    
.Lpass2_done:
    decq    %r14
    jmp     .Lstep_loop
    
.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
