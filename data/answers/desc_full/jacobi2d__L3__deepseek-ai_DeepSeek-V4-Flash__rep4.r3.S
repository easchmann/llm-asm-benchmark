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

    movq    %rsi, %r10        # r10 = n
    leaq    -2(%r10), %r11    # r11 = n-2 (inner size)
    
    # Load constant 0.2
    movsd   .Lconst(%rip), %xmm5
    
    # Main time step loop
    movq    %rdi, %r14        # tsteps
.Ltloop:
    testq   %r14, %r14
    jle     .Ldone

    # Step 1: compute B from A
    movq    $1, %r9           # row index i
.Li1:
    cmpq    %r11, %r9
    jge     .Lstep2

    # Compute row pointers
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

    # A[i-1][j]
    movq    %r9, %rax
    decq    %rax
    imulq   %r10, %rax
    leaq    (%rdx,%rax,8), %rax
    movsd   (%rax,%rbx,8), %xmm3

    # A[i+1][j]
    movq    %r9, %rax
    incq    %rax
    imulq   %r10, %rax
    leaq    (%rdx,%rax,8), %rax
    movsd   (%rax,%rbx,8), %xmm4

    # Sum and multiply by 0.2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm5, %xmm0

    # Store to B[i][j]
    movsd   %xmm0, (%r15)

    # Advance
    addq    $8, %r8
    addq    $8, %r15
    incq    %rbx
    jmp     .Lj1

.Lnextrow1:
    incq    %r9
    jmp     .Li1

.Lstep2:
    # Step 2: compute A from B
    movq    $1, %r9
.Li2:
    cmpq    %r11, %r9
    jge     .Lendstep

    # Compute row pointers for B
    movq    %r9, %rax
    imulq   %r10, %rax
    leaq    (%rcx,%rax,8), %r8   # r8 = &B[i][0]
    addq    $8, %r8              # &B[i][1]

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
    movsd   (%rax,%rbx,8), %xmm3

    # B[i+1][j]
    movq    %r9, %rax
    incq    %rax
    imulq   %r10, %rax
    leaq    (%rcx,%rax,8), %rax
    movsd   (%rax,%rbx,8), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm5, %xmm0

    # Store to A[i][j]
    movq    %r9, %rax
    imulq   %r10, %rax
    leaq    (%rdx,%rax,8), %rax
    movsd   %xmm0, (%rax,%rbx,8)

    addq    $8, %r8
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
    .align 8
.Lconst:
    .double 0.2

    .text
.Lfunc_end:
    .size jacobi2d, .Lfunc_end - jacobi2d
