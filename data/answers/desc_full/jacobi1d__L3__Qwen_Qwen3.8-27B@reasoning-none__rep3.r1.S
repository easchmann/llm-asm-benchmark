    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # void jacobi1d(long tsteps, long n, double *A, double *B)
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %rbp     # rbp = tsteps (counter)
    movq %rsi, %r15     # r15 = n
    movq %rdx, %r13     # r13 = A
    movq %rcx, %r14     # r14 = B

    # Compute n-1 for loop bounds
    leaq -1(%r15), %r12  # r12 = n - 1

    # Outer loop: repeat tsteps times
    .Louter_loop:
        # First pass: update B[1..n-2] from A
        # For i = 1 to n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
        # We use pointer-based iteration to avoid index multiplication

        # Set up pointers:
        # src_lo = A (A[0])
        # src_mid = A+8 (A[1])
        # src_hi = A+16 (A[2])
        # dst = A+8 (B[1])
        # We iterate until dst reaches A + (n-2)*8, i.e., B[n-2]

        leaq (%r13), %rbx          # rbx = A (points to A[0])
        leaq 8(%r14), %rax         # rax = B+8 (points to B[1])
        leaq 16(%r13), %rcx        # rcx = A+16 (points to A[2])
        # dst_end = B + (n-1)*8 = B + (n-1)*8
        # We stop when rax >= dst_end
        leaq (%r14, %r15, 8), %rsi  # rsi = B + n*8, so dst_end = B + (n-1)*8 = rsi - 8
        leaq -8(%rsi), %rsi          # rsi = B + (n-1)*8 = end pointer

        .Lb_loop:
            # Load A[i-1], A[i], A[i+1]
            movsd (%rbx), %xmm0      # A[i-1]
            addsd 8(%rbx), %xmm0     # A[i]
            addsd (%rcx), %xmm0      # A[i+1]

            # Multiply by 1/3
            movsd (%rip + .Linv3), %xmm1
            mulsd %xmm1, %xmm0

            # Store to B[i]
            movsd %xmm0, (%rax)

            # Advance pointers
            addq $8, %rbx
            addq $8, %rcx
            addq $8, %rax

            # Check if we've passed the last interior element
            cmpq %rsi, %rax
            jb .Lb_loop

        # Second pass: update A[1..n-2] from B
        # For i = 1 to n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0

        leaq (%r14), %rbx          # rbx = B (points to B[0])
        leaq 8(%r13), %rax         # rax = A+8 (points to A[1])
        leaq 16(%r14), %rcx        # rcx = B+16 (points to B[2])
        leaq (%r13, %r15, 8), %rsi  # rsi = A + n*8
        leaq -8(%rsi), %rsi          # rsi = A + (n-1)*8 = end pointer

        .La_loop:
            # Load B[i-1], B[i], B[i+1]
            movsd (%rbx), %xmm0      # B[i-1]
            addsd 8(%rbx), %xmm0     # B[i]
            addsd (%rcx), %xmm0      # B[i+1]

            # Multiply by 1/3
            movsd (%rip + .Linv3), %xmm1
            mulsd %xmm1, %xmm0

            # Store to A[i]
            movsd %xmm0, (%rax)

            # Advance pointers
            addq $8, %rbx
            addq $8, %rcx
            addq $8, %rax

            # Check if we've passed the last interior element
            cmpq %rsi, %rax
            jb .La_loop

        # Decrement outer loop counter
        decq %rbp
        jne .Louter_loop

    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .align 8
    .Linv3:
    # 1.0 / 3.0 in double precision = 0.33333333333333331482961625624739
    # Bit pattern: 0x3FD5555555555555
    .long 0x55555555
    .long 0x3FD55555

    .size jacobi1d, .-jacobi1d
