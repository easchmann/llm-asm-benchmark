    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 32
.LC0:
    .double 0.2, 0.2, 0.2, 0.2

    .text

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Half-step count = 2 * tsteps
    leaq    (%rdi, %rdi), %rdi   # rdi = 2 * tsteps

    # Load 0.2 into ymm15 (only need lower double for scalar)
    vbroadcastsd .LC0(%rip), %ymm15

    # Precompute 8*n
    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, %r13           # r13 = 8*n

    # Compute row limit: n-2 (number of interior rows)
    movq    %rsi, %r14
    subq    $2, %r14              # r14 = n-2

    # Compute vector end: 1 + ((n-2) & -4)
    movq    %r14, %rax
    andq    $-4, %rax
    addq    $1, %rax
    movq    %rax, %r15           # r15 = vector end

    # Compute scalar end: n-1 (exclusive, so process j=1..n-2 inclusive)
    movq    %rsi, %rax
    subq    $1, %rax
    movq    %rax, %rsi           # rsi now holds n-1 (scalar loop bound)

    .Lstep_loop:
    # Setup for this half-step
    # rdx = source, rcx = dest
    
    # Initialize row pointers for row 1
    # row_i-1 (up) = source
    movq    %rdx, %rbx
    # row_i (current) = source + 8*n
    leaq    (%rdx,%r13), %r10
    # row_i+1 (down) = source + 16*n
    leaq    (%rdx,%r13,2), %r12
    # dest row 1 = dest + 8*n
    leaq    (%rcx,%r13), %r11

    # r8 = row index i = 1
    movq    $1, %r8

    .Lrow_loop:
    cmpq    %r14, %r8
    jg      .Lrow_done           # if i > n-2, done

    # Process this row
    # vector part: j from 1 to r15-1
    movq    $1, %r9
    cmpq    %r15, %r9
    jge     .Lscalar_start

    .Lvector_loop:
    # Load 4 elements at (i, j), (i, j-1), (i, j+1), (i+1, j), (i-1, j)
    vmovupd (%r10,%r9,8), %ymm0      # centre
    vmovupd -8(%r10,%r9,8), %ymm1    # left
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1     # right
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1      # down
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1      # up
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    cmpq    %r15, %r9
    jl      .Lvector_loop

    .Lscalar_start:
    # scalar part: j from r9 to n-2
    .Lscalar_loop:
    cmpq    %rsi, %r9
    jge     .Lrow_advance       # past j = n-2, done

    # Load scalar values: centre + left + right + down + up
    movsd   (%r10,%r9,8), %xmm0
    movsd   -8(%r10,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%r10,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%r12,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%rbx,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0       # multiply by 0.2
    movsd   %xmm0, (%r11,%r9,8)

    incq    %r9
    jmp     .Lscalar_loop

    .Lrow_advance:
    # advance all row pointers by 8*n
    addq    %r13, %r10
    addq    %r13, %rbx
    addq    %r13, %r12
    addq    %r13, %r11
    incq    %r8
    jmp     .Lrow_loop

    .Lrow_done:
    # swap source and dest
    xchgq   %rdx, %rcx

    # decrement half-step counter
    decq    %rdi
    jnz     .Lstep_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size jacobi2d, .-jacobi2d
