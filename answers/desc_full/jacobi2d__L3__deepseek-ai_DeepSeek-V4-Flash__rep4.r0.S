    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Compute constants
    movq    %rsi, %r10        # r10 = n
    leaq    -2(%r10), %r11    # r11 = n-2 (inner size)
    movq    %rsi, %rax
    imulq   %r10, %rax        # n*n
    shlq    $3, %rax          # byte offset total
    
    # Pointer setup: end of A and B for loop boundary checks (not strictly needed)
    leaq    (%rdx,%rax), %r12
    leaq    (%rcx,%rax), %r13
    
    # Main time step loop
    movq    %rdi, %r14        # tsteps
.Ltloop:
    testq   %r14, %r14
    jle     .Ldone

    # Step 1: compute B from A
    # i from 1 to n-2
    movq    $1, %r9           # row index i
.Li1:
    cmpq    %r11, %r9
    jge     .Lstep2

    # Compute pointer for current row: A + i*n + 1
    movq    %r9, %rax
    imulq   %r10, %rax        # i*n
    leaq    (%rdx,%rax,8), %r8   # r8 = &A[i][0]
    leaq    (%rcx,%rax,8), %r15  # r15 = &B[i][0]
    addq    $8, %r8           # &A[i][1]
    addq    $8, %r15          # &B[i][1]

    # Inner column loop j from 1 to n-2
    movq    $1, %rbx
.Lj1:
    cmpq    %r11, %rbx
    jge     .Lnextrow1

    # Load A[i][j], A[i][j-1], A[i][j+1], A[i-1][j], A[i+1][j]
    movsd   (%r8), %xmm0      # A[i][j]
    movsd   -8(%r8), %xmm1    # A[i][j-1]
    movsd   8(%r8), %xmm2     # A[i][j+1]
    leaq    -8(%r8), %rax     # A[i-1][j] = A + (i-1)*n + j
    movq    %r9, %rcx
    decq    %rcx
    imulq   %r10, %rcx
    leaq    (%rdx,%rcx,8), %rcx
    addq    %rbx, %rcx
    shlq    $3, %rcx
    addq    %rdx, %rcx        # &A[i-1][j]
    movsd   (%rcx), %xmm3

    leaq    (%r8), %rax
    movq    %r9, %rcx
    incq    %rcx
    imulq   %r10, %rcx
    leaq    (%rdx,%rcx,8), %rcx
    addq    %rbx, %rcx
    shlq    $3, %rcx
    addq    %rdx, %rcx        # &A[i+1][j]
    movsd   (%rcx), %xmm4

    # Sum and multiply by 0.2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .Lconst, %xmm0

    # Store to B[i][j]
    movsd   %xmm0, (%r15)

    # Advance pointers and loop
    addq    $8, %r8
    addq    $8, %r15
    incq    %rbx
    jmp     .Lj1

.Lnextrow1:
    incq    %r9
    jmp     .Li1

.Lstep2:
    # Step 2: compute A from B (same structure)
    movq    $1, %r9
.Li2:
    cmpq    %r11, %r9
    jge     .Lendstep

    movq    %r9, %rax
    imulq   %r10, %rax
    leaq    (%rcx,%rax,8), %r8   # r8 = &B[i][0]
    # Note: rcx is currently B base, but we can't use rcx as base because modified? Use r15 for B row start
    movq    %r9, %rax
    imulq   %r10, %rax
    leaq    (%rcx,%rax,8), %r15  # &B[i][0]
    addq    $8, %r8              # &B[i][1]
    addq    $8, %r15             # &B[i][1]

    movq    $1, %rbx
.Lj2:
    cmpq    %r11, %rbx
    jge     .Lnextrow2

    # Load B[i][j], B[i][j-1], B[i][j+1], B[i-1][j], B[i+1][j]
    movsd   (%r8), %xmm0
    movsd   -8(%r8), %xmm1
    movsd   8(%r8), %xmm2

    # B[i-1][j]
    movq    %r9, %rax
    decq    %rax
    imulq   %r10, %rax
    leaq    (%rcx,%rax,8), %rax
    movsd   (%rax,%rbx,8), %xmm3   # but rbx is index; 8 allocated? Actually we need add offset
    # Better: compute address manually
    movq    %r9, %rax
    decq    %rax
    imulq   %r10, %rax
    addq    %rbx, %rax
    leaq    (%rcx,%rax,8), %rax
    movsd   (%rax), %xmm3

    # B[i+1][j]
    movq    %r9, %rax
    incq    %rax
    imulq   %r10, %rax
    addq    %rbx, %rax
    leaq    (%rcx,%rax,8), %rax
    movsd   (%rax), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .Lconst, %xmm0

    # Store to A[i][j] (using rdx base)
    movq    %r9, %rax
    imulq   %r10, %rax
    addq    %rbx, %rax
    leaq    (%rdx,%rax,8), %rax
    movsd   %xmm0, (%rax)

    addq    $8, %r8
    addq    $8, %r15
    incq    %rbx
    jmp     .Lj2

.Lnextrow2:
    incq    %r9
    jmp     .Li2

.Lendstep:
    decq    %r14
    jmp     .Ltloop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.Lconst:
    .double 0.2
    .size jacobi2d, .-jacobi2d
