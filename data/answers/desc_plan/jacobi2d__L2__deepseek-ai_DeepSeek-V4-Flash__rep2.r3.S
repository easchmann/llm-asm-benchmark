    .section .rodata
    .align 32
point_two:
    .double 0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    # Save callee-saved registers: rbx, r12, r13, r14, r15
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    #   rdi = tsteps
    #   rsi = n
    #   rdx = A
    #   rcx = B

    movq    %rsi, %r13          # r13 = n
    leaq    -2(%r13), %r14      # r14 = n - 2 (number of interior rows/cols)
    movq    %r13, %r8
    shlq    $3, %r8             # r8 = n * 8 (row stride in bytes)

    # Main iteration over tsteps (we do pairs of steps)
    movq    %rdi, %r15          # r15 = remaining tsteps counter

tstep_loop:
    testq   %r15, %r15
    jz      done_all

    # ---- Step 1: Compute B from A ----
    movq    $1, %r11            # i = 1 (row index, 1-based, 1..n-2)
AB_row_loop_start:
    cmpq    %r14, %r11
    jg      AB_row_loop_end

    # Pointer to row i of A: A + i*n*8 + 8 (skip column 0)
    movq    %rdx, %rbx
    movq    %r11, %rax
    imulq   %r8, %rax           # rax = i * row_stride
    addq    %rax, %rbx
    addq    $8, %rbx            # rbx = A + i*n*8 + 8 (start of interior)

    # Pointer to row i of B: B + i*n*8 + 8
    movq    %rcx, %r12
    addq    %rax, %r12
    addq    $8, %r12            # r12 = B + i*n*8 + 8

    # Vector loop: process 8 doubles (64 bytes) at a time
    xorq    %r9, %r9            # j offset in doubles (0 = column 1)
    movq    %r14, %r10
    subq    $8, %r10            # r10 = n-10, last valid j offset for vector (so j+7 <= n-2)

    cmpq    %r10, %r9
    jg      AB_vector_done

AB_vector_loop:
    # Load center row
    vmovupd (%rbx,%r9,8), %ymm0
    # Load left neighbor (offset -8)
    vmovupd -8(%rbx,%r9,8), %ymm1
    # Load right neighbor (offset +8)
    vmovupd 8(%rbx,%r9,8), %ymm2

    # Up neighbor: row i-1
    cmpq    $1, %r11
    je      AB_no_up
    subq    %r8, %rbx
    vmovupd (%rbx,%r9,8), %ymm3
    addq    %r8, %rbx
    jmp     AB_got_up
AB_no_up:
    vmovupd %ymm0, %ymm3
AB_got_up:

    # Down neighbor: row i+1
    cmpq    %r14, %r11
    je      AB_no_down
    addq    %r8, %rbx
    vmovupd (%rbx,%r9,8), %ymm4
    subq    %r8, %rbx
    jmp     AB_got_down
AB_no_down:
    vmovupd %ymm0, %ymm4
AB_got_down:

    # Sum all five vectors
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmovupd point_two(%rip), %ymm5
    vmulpd  %ymm5, %ymm0, %ymm0

    # Store to B
    vmovupd %ymm0, (%r12,%r9,8)

    addq    $8, %r9
    cmpq    %r10, %r9
    jle     AB_vector_loop

AB_vector_done:

    # Scalar remainder (columns j = n-9..n-2 if n-2 not multiple of 8)
    cmpq    %r14, %r9
    jg      AB_row_done_inner

AB_scalar_loop:
    # Load center
    movsd   (%rbx,%r9,8), %xmm0
    # Left neighbor
    addsd   -8(%rbx,%r9,8), %xmm0
    # Right neighbor
    addsd   8(%rbx,%r9,8), %xmm0

    # Up neighbor
    cmpq    $1, %r11
    je      AB_scalar_no_up
    subq    %r8, %rbx
    addsd   (%rbx,%r9,8), %xmm0
    addq    %r8, %rbx
AB_scalar_no_up:

    # Down neighbor
    cmpq    %r14, %r11
    je      AB_scalar_no_down
    addq    %r8, %rbx
    addsd   (%rbx,%r9,8), %xmm0
    subq    %r8, %rbx
AB_scalar_no_down:

    mulsd   point_two(%rip), %xmm0
    movsd   %xmm0, (%r12,%r9,8)

    incq    %r9
    cmpq    %r14, %r9
    jle     AB_scalar_loop

AB_row_done_inner:
    incq    %r11
    jmp     AB_row_loop_start

AB_row_loop_end:
    # Decrement tsteps remaining
    decq    %r15
    jz      done_all            # If odd tsteps, we're done after A->B

    # ---- Step 2: Compute A from B ----
    movq    $1, %r11            # i = 1
BA_row_loop_start:
    cmpq    %r14, %r11
    jg      BA_row_loop_end_inner

    # Pointer to row i of B (source): B + i*n*8 + 8
    movq    %rcx, %rbx
    movq    %r11, %rax
    imulq   %r8, %rax
    addq    %rax, %rbx
    addq    $8, %rbx

    # Pointer to row i of A (dest): A + i*n*8 + 8
    movq    %rdx, %r12
    addq    %rax, %r12
    addq    $8, %r12

    # Vector loop
    xorq    %r9, %r9
    movq    %r14, %r10
    subq    $8, %r10

    cmpq    %r10, %r9
    jg      BA_vector_done

BA_vector_loop:
    vmovupd (%rbx,%r9,8), %ymm0
    vmovupd -8(%rbx,%r9,8), %ymm1
    vmovupd 8(%rbx,%r9,8), %ymm2

    cmpq    $1, %r11
    je      BA_no_up
    subq    %r8, %rbx
    vmovupd (%rbx,%r9,8), %ymm3
    addq    %r8, %rbx
    jmp     BA_got_up
BA_no_up:
    vmovupd %ymm0, %ymm3
BA_got_up:

    cmpq    %r14, %r11
    je      BA_no_down
    addq    %r8, %rbx
    vmovupd (%rbx,%r9,8), %ymm4
    subq    %r8, %rbx
    jmp     BA_got_down
BA_no_down:
    vmovupd %ymm0, %ymm4
BA_got_down:

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd point_two(%rip), %ymm5
    vmulpd  %ymm5, %ymm0, %ymm0

    vmovupd %ymm0, (%r12,%r9,8)

    addq    $8, %r9
    cmpq    %r10, %r9
    jle     BA_vector_loop

BA_vector_done:

    # Scalar remainder
    cmpq    %r14, %r9
    jg      BA_row_done_inner

BA_scalar_loop:
    movsd   (%rbx,%r9,8), %xmm0
    addsd   -8(%rbx,%r9,8), %xmm0
    addsd   8(%rbx,%r9,8), %xmm0

    cmpq    $1, %r11
    je      BA_scalar_no_up
    subq    %r8, %rbx
    addsd   (%rbx,%r9,8), %xmm0
    addq    %r8, %rbx
BA_scalar_no_up:

    cmpq    %r14, %r11
    je      BA_scalar_no_down
    addq    %r8, %rbx
    addsd   (%rbx,%r9,8), %xmm0
    subq    %r8, %rbx
BA_scalar_no_down:

    mulsd   point_two(%rip), %xmm0
    movsd   %xmm0, (%r12,%r9,8)

    incq    %r9
    cmpq    %r14, %r9
    jle     BA_scalar_loop

BA_row_done_inner:
    incq    %r11
    jmp     BA_row_loop_start

BA_row_loop_end_inner:
    decq    %r15
    jmp     tstep_loop

done_all:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
