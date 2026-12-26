    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 32
point_two:
    .double 0.2
    .double 0.2
    .double 0.2
    .double 0.2

    .text
jacobi2d:
    # Save callee-saved registers we use
    pushq   %rbx
    pushq   %r12

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Compute bytes per row = 8*n
    leaq    (%rsi,%rsi,8), %r13   # r13 = 8*n

    # Double the number of steps (half-steps)
    imulq   $2, %rdi, %rdi        # rdi = 2*tsteps

    # Load 0.2 broadcast into ymm15
    leaq    point_two(%rip), %rax
    vbroadcastsd (%rax), %ymm15

    # Compute end of vector loop: 1 + ((n-2) & -4)
    leaq    -2(%rsi), %rax        # rax = n-2
    andq    $-4, %rax             # align down to multiple of 4
    leaq    1(%rax), %rax         # rax = 1 + aligned count

    # Set up source/dest pointers
    # We'll use r9 = source base (A or B), r10 = dest base
    movq    %rdx, %r9             # r9 = A
    movq    %rcx, %r10            # r10 = B

.loop_halfstep:
    # For this half-step:
    # rdx = source row i (current)
    # rbx = source row i-1
    # r12 = source row i+1
    # r11 = dest row i
    
    # Initialize row pointers for i=1
    movq    %r9, %rdx            # source base (row 0)
    addq    %r13, %rdx           # rdx = row 1 (source current)
    
    movq    %r9, %rbx            # rbx = row 0 (source - 1)
    movq    %rdx, %r12
    addq    %r13, %r12           # r12 = row 2 (source + 1)
    
    movq    %r10, %r11
    addq    %r13, %r11           # r11 = row 1 (dest)

    movq    $1, %r8              # r8 = i (row index)

.row_loop:
    cmpq    %rsi, %r8            # i < n-1?
    jge     .end_row_loop

    # Process row i
    movq    $1, %r9              # r9 = j (column)

    # Vector part: while j < rax
    cmpq    %rax, %r9
    jge     .scalar_part

.vector_loop:
    # Load centre, left, right, top, bottom, sum, multiply, store
    vmovupd (%rdx,%r9,8), %ymm0          # centre: row i, col j
    vmovupd -8(%rdx,%r9,8), %ymm1        # left: col j-1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%r9,8), %ymm1         # right: col j+1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1          # top: row i-1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1          # bottom: row i+1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)          # store to dest

    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .vector_loop

.scalar_part:
    cmpq    %rsi, %r9            # j < n-1?
    jge     .row_done

.scalar_loop:
    # Scalar 1 element
    movsd   (%rdx,%r9,8), %xmm0  # centre
    movsd   -8(%rdx,%r9,8), %xmm1 # left
    addsd   %xmm1, %xmm0
    movsd   8(%rdx,%r9,8), %xmm1 # right
    addsd   %xmm1, %xmm0
    movsd   (%rbx,%r9,8), %xmm1  # top
    addsd   %xmm1, %xmm0
    movsd   (%r12,%r9,8), %xmm1  # bottom
    addsd   %xmm1, %xmm0
    movsd   point_two(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%r9,8)

    incq    %r9
    cmpq    %rsi, %r9
    jl      .scalar_loop

.row_done:
    # Advance all four row pointers by one row
    addq    %r13, %rdx
    addq    %r13, %rbx
    addq    %r13, %r12
    addq    %r13, %r11
    incq    %r8
    jmp     .row_loop

.end_row_loop:
    # Swap source and dest bases
    movq    %r9, %rax
    movq    %r10, %r9
    movq    %rax, %r10

    # Decrement half-step counter
    decq    %rdi
    jnz     .loop_halfstep

    # Restore and return
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size jacobi2d, .-jacobi2d
