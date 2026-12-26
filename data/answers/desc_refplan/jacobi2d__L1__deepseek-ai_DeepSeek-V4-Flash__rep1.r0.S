    .text
    .globl jacobi2d

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Compute 2*tsteps (half-steps)
    leaq    (%rdi,%rdi), %r15   # r15 = half-step counter
    
    # Save original n and compute row increment = 8*n
    movq    %rsi, %r14          # r14 = original n
    shlq    $3, %rsi            # rsi = 8*n = row increment bytes
    movq    %rsi, %r12          # r12 = row increment
    
    # Load 0.2 into ymm15
    vbroadcastsd .Ldbl_02(%rip), %ymm15
    
    # Set up constants:
    leaq    -2(%r14), %r13      # r13 = n-2 (max row and column index for interior)
    
    # Save base pointers for swapping
    # We'll use stack [rsp] for source base, [rsp+8] for dest base
    subq    $16, %rsp
    movq    %rdx, (%rsp)        # source base (initially A)
    movq    %rcx, 8(%rsp)       # dest base (initially B)
    
    # r15 = half-step counter (from 2*tsteps down to 0)
    
.Lhalf_step:
    # Check if any half-steps remain
    testq   %r15, %r15
    jz      .Ldone
    
    # Load current source and dest bases
    movq    (%rsp), %rdx        # rdx = source base
    movq    8(%rsp), %rcx       # rcx = dest base
    
    # Set up row pointers for i=1:
    # rbx = source row 0 (i-1)
    # r10 = source row 1 (i)
    # r11 = source row 2 (i+1)
    # rdx = destination row 1 (we'll use rdx for dest pointer)
    
    leaq    (%rdx,%r12), %r10   # r10 = source row 1
    movq    %rdx, %rbx          # rbx = source row 0
    leaq    (%r10,%r12), %r11   # r11 = source row 2
    
    leaq    (%rcx,%r12), %rdx   # rdx = dest row 1
    
    # Loop over rows: for (i=1; i <= n-2; i++)
    movq    $1, %r8             # i = 1
    cmpq    %r13, %r8
    jg      .Lswap              # if 1 > n-2 (only for n=2, but n>=3 so always at least one row)
    # Actually for n=3, n-2=1, so we have exactly one row.
    
.Lrow_loop:
    # Compute vector end: rax = 1 + ((n-2) & -4)
    movq    %r13, %rax
    andq    $-4, %rax
    incq    %rax                 # rax = first scalar column index
    
    # Vector loop: j from 1 to rax-1 step 4
    movq    $1, %r9              # j = 1
    cmpq    %r9, %rax
    jle     .Lscalar_loop
    
.Lvector_loop:
    # Load centre, left, right from row i (r10)
    vmovupd (%r10,%r9,8), %ymm0        # A[i][j..j+3]
    vmovupd -8(%r10,%r9,8), %ymm1      # A[i][j-1..j+2] (left)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1       # A[i][j+1..j+4] (right)
    vaddpd  %ymm1, %ymm0, %ymm0
    
    # Load up from row i-1 (rbx)
    vmovupd (%rbx,%r9,8), %ymm1        # A[i-1][j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    
    # Load down from row i+1 (r11)
    vmovupd (%r11,%r9,8), %ymm1        # A[i+1][j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r9,8)        # store to B[i][j..j+3]
    
    addq    $4, %r9
    cmpq    %r9, %rax
    jg      .Lvector_loop
    
.Lscalar_loop:
    cmpq    %r13, %r9           # while j <= n-2
    jg      .Lrow_next
    
.Lscalar_inner:
    vmovsd  (%r10,%r9,8), %xmm0
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
    vaddsd  (%r11,%r9,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r9,8)
    
    incq    %r9
    cmpq    %r13, %r9
    jle     .Lscalar_inner
    
.Lrow_next:
    # Advance pointers to next row
    addq    %r12, %r10
    addq    %r12, %rbx
    addq    %r12, %r11
    addq    %r12, %rdx
    
    incq    %r8                 # i++
    cmpq    %r13, %r8
    jle     .Lrow_loop
    
.Lswap:
    # Swap source and dest bases in stack
    movq    (%rsp), %rax
    movq    8(%rsp), %rcx
    movq    %rcx, (%rsp)
    movq    %rax, 8(%rsp)
    
    decq    %r15                # decrement half-step counter
    jmp     .Lhalf_step
    
.Ldone:
    # Cleanup
    addq    $16, %rsp
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.Ldbl_02:   .double 0.2
    .text
