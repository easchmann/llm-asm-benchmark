    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

    # Constant 0.2 in read-only data
    .section .rodata
.LC0:
    .double 0.2
    .text

jacobi2d:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Copy arguments to callee-saved
    movq    %rdi, %r12      # tsteps
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # B

    # Load 0.2 constant into xmm0
    movsd   .LC0(%rip), %xmm0

    # Compute n - 2
    movq    %r13, %rbx
    subq    $2, %rbx        # rbx = n - 2 (loop bound for rows/cols)

    # Compute stride in bytes = n * 8
    movq    %r13, %rbp
    shlq    $3, %rbp        # rbp = n * 8

    # Check if tsteps == 0 (not required, but safe)
    testq   %r12, %r12
    jz      .L_done

    # Outer loop over tsteps
.L_tstep_loop:

        # ---------------- Pass 1: update B from A ----------------
        # Initialize row base pointers for i = 1
        movq    %r14, %rsi          # A_prev = A (row 0)
        movq    %rsi, %rdi
        addq    %rbp, %rdi          # A_curr = A + stride (row 1)
        movq    %rdi, %rdx
        addq    %rbp, %rdx          # A_next = A + 2*stride (row 2)
        movq    %r15, %r8
        addq    %rbp, %r8           # B_out = B + stride (row 1)

        movq    $1, %r9             # i = 1

.L_row_B:
        cmpq    %rbx, %r9           # while (i <= n-2)
        jg      .L_end_B

        # Setup inner column loop
        movq    %rsi, %rcx
        addq    $8, %rcx            # ptr to A[i-1][j] (j=1)
        movq    %rdi, %r10
        addq    $8, %r10            # ptr to A[i][j] (j=1)
        movq    %rdx, %r11
        addq    $8, %r11            # ptr to A[i+1][j] (j=1)
        movq    %r8, %rax
        addq    $8, %rax            # ptr to B[i][j] (j=1)

        movq    %rbx, %r13          # column counter = n-2

.L_inner_B:
        # Load five neighbours and accumulate
        movsd   (%rcx), %xmm1       # A[i-1][j]
        movsd   -8(%r10), %xmm2     # A[i][j-1]
        addsd   %xmm2, %xmm1
        movsd   (%r10), %xmm2       # A[i][j]
        addsd   %xmm2, %xmm1
        movsd   8(%r10), %xmm2      # A[i][j+1]
        addsd   %xmm2, %xmm1
        movsd   (%r11), %xmm2       # A[i+1][j]
        addsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1        # * 0.2
        movsd   %xmm1, (%rax)       # store to B[i][j]

        # Advance pointers by 8 bytes
        addq    $8, %rcx
        addq    $8, %r10
        addq    $8, %r11
        addq    $8, %rax
        decq    %r13
        jnz     .L_inner_B

        # Move to next row (i++)
        addq    %rbp, %rsi          # A_prev = A_curr
        addq    %rbp, %rdi          # A_curr = A_next
        addq    %rbp, %rdx          # A_next = A_next + stride
        addq    %rbp, %r8           # B_out = B_out + stride
        incq    %r9
        jmp     .L_row_B

.L_end_B:

        # ---------------- Pass 2: update A from B ----------------
        # Now source is B, destination is A. Swap roles.
        movq    %r15, %rsi          # B_prev = B (row 0)
        movq    %rsi, %rdi
        addq    %rbp, %rdi          # B_curr = B + stride (row 1)
        movq    %rdi, %rdx
        addq    %rbp, %rdx          # B_next = B + 2*stride (row 2)
        movq    %r14, %r8
        addq    %rbp, %r8           # A_out = A + stride (row 1)

        movq    $1, %r9             # i = 1

.L_row_A:
        cmpq    %rbx, %r9
        jg      .L_end_A

        movq    %rsi, %rcx
        addq    $8, %rcx            # ptr to B[i-1][j]
        movq    %rdi, %r10
        addq    $8, %r10            # ptr to B[i][j]
        movq    %rdx, %r11
        addq    $8, %r11            # ptr to B[i+1][j]
        movq    %r8, %rax
        addq    $8, %rax            # ptr to A[i][j]

        movq    %rbx, %r13          # column counter

.L_inner_A:
        movsd   (%rcx), %xmm1       # B[i-1][j]
        movsd   -8(%r10), %xmm2     # B[i][j-1]
        addsd   %xmm2, %xmm1
        movsd   (%r10), %xmm2       # B[i][j]
        addsd   %xmm2, %xmm1
        movsd   8(%r10), %xmm2      # B[i][j+1]
        addsd   %xmm2, %xmm1
        movsd   (%r11), %xmm2       # B[i+1][j]
        addsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, (%rax)       # store to A[i][j]

        addq    $8, %rcx
        addq    $8, %r10
        addq    $8, %r11
        addq    $8, %rax
        decq    %r13
        jnz     .L_inner_A

        addq    %rbp, %rsi
        addq    %rbp, %rdi
        addq    %rbp, %rdx
        addq    %rbp, %r8
        incq    %r9
        jmp     .L_row_A

.L_end_A:

        # Decrement tsteps and loop if more remain
        decq    %r12
        jnz     .L_tstep_loop

.L_done:
        # Restore callee-saved registers
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

    .size   jacobi2d, .-jacobi2d
