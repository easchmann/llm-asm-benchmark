/* jacobi2d.S — x86-64, AT&T syntax, System V */
    .text
    .globl jacobi2d

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    # Save callee-saved registers we use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rsi
    pushq   %rdi

    # r8 = n, r9 = tsteps
    movq    %rsi, %r8
    movq    %rdi, %r9

    # Check if we have enough rows/cols (interior at least 1)
    cmp     $3, %r8
    jl      .done

    # Compute constants:
    # stride = n (in doubles)
    # interior start i = 1, j = 1
    # last interior i = n-2, j = n-2

    # Precompute addresses for the inner loops
    # A base: rdx, B base: rcx

    # Initialize for outer loop over tsteps
    xorl    %r10d, %r10d          # t = 0
.loop_tsteps:
    cmpq    %r9, %r10
    jge     .done

    # Step 1: compute B from A
    # for i = 1 to n-2
    movq    $1, %r11              # i
.L_i_loop:
    cmpq    $1, %r8
    jz      .after_i_loop_b
    cmpq    %r8, %r11
    jge     .after_i_loop_b       # i >= n-1? skip (we want i <= n-2)

    # for j = 1 to n-2
    movq    $1, %r12              # j
.L_j_loop_b:
    cmpq    %r8, %r12
    jge     .next_i_b

    # Compute A indices
    # A[i][j], A[i][j-1], A[i][j+1], A[i+1][j], A[i-1][j]
    imulq   %r8, %r11, %r13       # i * n
    movq    %r13, %r14
    addq    %r12, %r14            # r14 = i*n + j

    # load A[i][j]
    movsd   (%rdx,%r14,8), %xmm0

    # A[i][j-1]
    movq    %r14, %r15
    subq    $1, %r15
    movsd   (%rdx,%r15,8), %xmm1

    # A[i][j+1]
    movq    %r14, %r15
    addq    $1, %r15
    movsd   (%rdx,%r15,8), %xmm2

    # A[i+1][j] → (i+1)*n + j
    movq    %r11, %r15
    incq    %r15
    imulq   %r8, %r15, %r15
    addq    %r12, %r15
    movsd   (%rdx,%r15,8), %xmm3

    # A[i-1][j] → (i-1)*n + j
    movq    %r11, %r15
    decq    %r15
    imulq   %r8, %r15, %r15
    addq    %r12, %r15
    movsd   (%rdx,%r15,8), %xmm4

    # sum = A[i][j] + others
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .L05(%rip), %xmm0    # multiply by 0.2

    # store to B[i][j]
    movq    %r13, %r14
    addq    %r12, %r14
    movsd   %xmm0, (%rcx,%r14,8)

    incq    %r12
    jmp     .L_j_loop_b
.next_i_b:
    incq    %r11
    jmp     .L_i_loop
.after_i_loop_b:

    # Step 2: compute A from B (similar)
    movq    $1, %r11
.L_i_loop_a:
    cmpq    %r8, %r11
    jge     .after_i_loop_a

    movq    $1, %r12
.L_j_loop_a:
    cmpq    %r8, %r12
    jge     .next_i_a

    imulq   %r8, %r11, %r13
    movq    %r13, %r14
    addq    %r12, %r14

    movsd   (%rcx,%r14,8), %xmm0   # B[i][j]

    movq    %r14, %r15
    subq    $1, %r15
    movsd   (%rcx,%r15,8), %xmm1   # B[i][j-1]

    movq    %r14, %r15
    addq    $1, %r15
    movsd   (%rcx,%r15,8), %xmm2   # B[i][j+1]

    movq    %r11, %r15
    incq    %r15
    imulq   %r8, %r15, %r15
    addq    %r12, %r15
    movsd   (%rcx,%r15,8), %xmm3   # B[i+1][j]

    movq    %r11, %r15
    decq    %r15
    imulq   %r8, %r15, %r15
    addq    %r12, %r15
    movsd   (%rcx,%r15,8), %xmm4   # B[i-1][j]

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .L05(%rip), %xmm0

    movq    %r13, %r14
    addq    %r12, %r14
    movsd   %xmm0, (%rdx,%r14,8)   # store to A[i][j]

    incq    %r12
    jmp     .L_j_loop_a
.next_i_a:
    incq    %r11
    jmp     .L_i_loop_a
.after_i_loop_a:

    incq    %r10
    jmp     .loop_tsteps

.done:
    popq    %rdi
    popq    %rsi
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.L05:
    .double 0.2
    .text
