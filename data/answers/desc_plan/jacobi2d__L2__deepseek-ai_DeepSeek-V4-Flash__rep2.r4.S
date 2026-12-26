    .section .rodata
    .align 32
point_two:
    .double 0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    # Save callee-saved registers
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
    leaq    -2(%r13), %r14      # r14 = n - 2 (interior count)
    movq    %r13, %r8
    shlq    $3, %r8             # r8 = n * 8 (row stride in bytes)

    movq    %rdi, %r15          # r15 = remaining tsteps

tstep_loop:
    testq   %r15, %r15
    jz      done_all

    # Step 1: Compute B from A (source=A, dest=B)
    # A in rdx, B in rcx
    # We'll use rbx for source row, r12 for dest row
    movq    $1, %r11            # i = 1

AB_row_loop:
    cmpq    %r14, %r11
    jg      AB_row_loop_end

    # Source row (A) at row i, column 1
    movq    %rdx, %rbx
    movq    %r11, %rax
    imulq   %r8, %rax           # i * row_stride
    addq    %rax, %rbx
    addq    $8, %rbx            # skip column 0

    # Dest row (B) at row i, column 1
    movq    %rcx, %r12
    addq    %rax, %r12
    addq    $8, %r12

    # Vector loop: process 8 columns at a time
    xorq    %r9, %r9            # j = 0 (column 1 relative)
    movq    %r14, %r10
    subq    $8, %r10            # max j for vector (so j+7 <= n-2)

    cmpq    %r10, %r9
    jg      AB_vector_done

AB_vector_loop:
    # Load center row
    vmovupd (%rbx,%r9,8), %ymm0
    # Left neighbor
    vmovupd -8(%rbx,%r9,8), %ymm1
    # Right neighbor
    vmovupd 8(%rbx,%r9,8), %ymm2

    # Up neighbor (row i-1) - always exists since i>=1
    subq    %r8, %rbx
    vmovupd (%rbx,%r9,8), %ymm3
    addq    %r8, %rbx

    # Down neighbor (row i+1) - always exists since i<=n-2
    addq    %r8, %rbx
    vmovupd (%rbx,%r9,8), %ymm4
    subq    %r8, %rbx

    # Sum all five
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmovupd point_two(%rip), %ymm5
    vmulpd  %ymm5, %ymm0, %ymm0

    # Store to dest
    vmovupd %ymm0, (%r12,%r9,8)

    addq    $8, %r9
    cmpq    %r10, %r9
    jle     AB_vector_loop

AB_vector_done:

    # Scalar remainder
    cmpq    %r14, %r9
    jg      AB_row_done

AB_scalar_loop:
    movsd   (%rbx,%r9,8), %xmm0
    addsd   -8(%rbx,%r9,8), %xmm0
    addsd   8(%rbx,%r9,8), %xmm0

    # Up and down neighbors
    subq    %r8, %rbx
    addsd   (%rbx,%r9,8), %xmm0
    addq    %r8, %rbx

    addq    %r8, %rbx
    addsd   (%rbx,%r9,8), %xmm0
    subq    %r8, %rbx

    mulsd   point_two(%rip), %xmm0
    movsd   %xmm0, (%r12,%r9,8)

    incq    %r9
    cmpq    %r14, %r9
    jle     AB_scalar_loop

AB_row_done:
    incq    %r11
    jmp     AB_row_loop

AB_row_loop_end:
    decq    %r15
    jz      done_all            # odd tsteps - done after A->B

    # Step 2: Compute A from B (source=B, dest=A)
    movq    $1, %r11            # i = 1

BA_row_loop:
    cmpq    %r14, %r11
    jg      BA_row_loop_end

    # Source row (B) at row i, column 1
    movq    %rcx, %rbx
    movq    %r11, %rax
    imulq   %r8, %rax
    addq    %rax, %rbx
    addq    $8, %rbx

    # Dest row (A) at row i, column 1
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

    subq    %r8, %rbx
    vmovupd (%rbx,%r9,8), %ymm3
    addq    %r8, %rbx

    addq    %r8, %rbx
    vmovupd (%rbx,%r9,8), %ymm4
    subq    %r8, %rbx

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
    jg      BA_row_done

BA_scalar_loop:
    movsd   (%rbx,%r9,8), %xmm0
    addsd   -8(%rbx,%r9,8), %xmm0
    addsd   8(%rbx,%r9,8), %xmm0

    subq    %r8, %rbx
    addsd   (%rbx,%r9,8), %xmm0
    addq    %r8, %rbx

    addq    %r8, %rbx
    addsd   (%rbx,%r9,8), %xmm0
    subq    %r8, %rbx

    mulsd   point_two(%rip), %xmm0
    movsd   %xmm0, (%r12,%r9,8)

    incq    %r9
    cmpq    %r14, %r9
    jle     BA_scalar_loop

BA_row_done:
    incq    %r11
    jmp     BA_row_loop

BA_row_loop_end:
    decq    %r15
    jmp     tstep_loop

done_all:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
