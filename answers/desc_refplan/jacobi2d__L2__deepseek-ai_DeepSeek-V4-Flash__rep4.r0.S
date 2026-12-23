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
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    leaq    (%rsi,%rsi,8), %r13   # r13 = 8*n  (bytes per row)
    imulq   $2, %rdi, %rdi        # rdi = 2*tsteps (half-steps)
    leaq    point_two(%rip), %rax
    vbroadcastsd (%rax), %ymm15   # ymm15 = 0.2 broadcast

    # compute end of vector loop: 1 + ((n-2) & -4)
    leaq    -2(%rsi), %rax        # rax = n-2
    andq    $-4, %rax             # align down to multiple of 4
    leaq    1(%rax), %rax         # rax = 1 + aligned count

    # Save original A and B for restoring loop parameters? Actually we just swap pointers each pass.
    movq    %rdx, %r9             # r9 = A (will become source/dest in loop)
    movq    %rcx, %r10            # r10 = B (will be dest/source)

.loop_halfstep:
    # For each half-step: source starts at row1
    movq    %r9, %r11             # r11 = src base (row 0)
    addq    %r13, %r11            # r11 = row 1 (source i=1)
    movq    %r11, %rdx            # rdx = source row i
    subq    %r13, %rdx            # rdx = source row i-1 = row 0
    leaq    (%r11,%r13), %r12     # r12 = source row i+1 = row 2
    movq    %r10, %rcx            # rcx = dest row i = row 1
    addq    %r13, %rcx            # rcx = dest row 1

    movq    $1, %r8               # r8 = i (row index), from 1 to n-2
  
.row_loop:
    cmpq    %rsi, %r8             # if i >= n-1? actually we loop while i < n-1
    jge     .end_row_loop
    # Row loop: process row i
    movq    $1, %r9               # r9 = j column

    # Vector part: for j=1 while j < rax
    cmpq    %rax, %r9
    jge     .scalar_part

.vector_loop:
    # Load centre, left, right, top, bottom, sum them, multiply, store
    vmovupd (%rdx,%r9,8), %ymm0          # centre: row i, col j
    vmovupd -8(%rdx,%r9,8), %ymm1        # left: row i, col j-1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%r9,8), %ymm1         # right: row i, col j+1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r11,%r9,8), %ymm1          # top: row i-1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1          # bottom: row i+1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r9,8)          # store to dest

    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .vector_loop

.scalar_part:
    cmpq    %rsi, %r9               # while j < n-1
    jge     .row_done
.scalar_loop:
    # scalar: 1 element
    movsd   (%rdx,%r9,8), %xmm0     # centre
    movsd   -8(%rdx,%r9,8), %xmm1   # left
    addsd   %xmm1, %xmm0
    movsd   8(%rdx,%r9,8), %xmm1    # right
    addsd   %xmm1, %xmm0
    movsd   (%r11,%r9,8), %xmm1     # top
    addsd   %xmm1, %xmm0
    movsd   (%r12,%r9,8), %xmm1     # bottom
    addsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0            # but ymm15 has 0.2 broadcast to 4 doubles, scalar part needs low double
    # Actually using scalar 0.2 constant
    movsd   point_two(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx,%r9,8)
    incq    %r9
    cmpq    %rsi, %r9
    jl      .scalar_loop

.row_done:
    # advance row pointers and increment i
    addq    %r13, %rdx
    addq    %r13, %r11
    addq    %r13, %r12
    addq    %r13, %rcx
    incq    %r8
    jmp     .row_loop

.end_row_loop:
    # swap source and dest pointers (r9 and r10)
    movq    %r9, %r8
    movq    %r10, %r9
    movq    %r8, %r10

    # decrement half-step counter
    decq    %rdi
    jnz     .loop_halfstep

    # restore callee-saved and return
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size jacobi2d, .-jacobi2d
