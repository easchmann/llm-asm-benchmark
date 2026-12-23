    .text
    .globl jacobi2d
    .type jacobi2d, @function

    # Constants
    .set ZERO256, 0x00000000000000000000000000000000

    # We need a constant 0.2 as a 256-bit vector.
    # 0.2 = 0x3FC999999999999A
    # We'll load it from memory at the top of the function or use a .data section.
    # Since we can't use .data for local constants easily in a single file without more context,
    # let's put it in .rodata.

    .section .rodata
    .align 32
    .Lc0256:
        .double 0.2, 0.2, 0.2, 0.2

    .text

jacobi2d:
    # void jacobi2d(long tsteps, long n, double *A, double *B)
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # Save callee-saved registers we might use
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r8
    push   %r9

    # Map arguments to registers
    mov    %rdi, %r11       # tsteps
    mov    %rsi, %r10       # n
    mov    %rdx, %r12       # A
    mov    %rcx, %r13       # B

    # n is in r10
    # interior size: from 1 to n-2 inclusive
    # so number of interior points in a row = n - 2
    # if n <= 2, no interior points, but problem says n >= 3
    # interior count = n - 2

    mov    %r10, %r14
    sub    $2, %r14         # r14 = n-2 = number of interior columns
    # r14 is also the number of interior rows (since symmetric square)
    # So we iterate i from 1 to n-2, j from 1 to n-2

    # If n <= 2, we skip, but n >= 3 per spec.
    # Let's handle the case where r14 <= 0 (shouldn't happen but safe)
    cmp    $0, %r14
    jle    .Ldone

    # We'll use vector width of 4 doubles (256 bits)
    # For each row, process j in chunks of 4
    # We need to handle the remainder

    # r15 = number of full vector iterations per row = (n-2) / 4
    # We'll process row by row

    # Let's think about the structure:
    # Outer loop: tsteps (r11)
    #   Inner loop: for each interior i (r12i from 1 to n-2)
    #     First pass: compute B[i][j] from A
    #     Second pass: compute A[i][j] from B
    #   But we need to process all i for first pass, then all i for second pass?
    #   Wait, the spec says:
    #     repeat tsteps times:
    #       for each interior point: B <- 0.2 * (neighbors of A)
    #       for each interior point: A <- 0.2 * (neighbors of B)
    #   So it's two complete passes per timestep.

    # Let me restructure:
    # for (long t = 0; t < tsteps; t++) {
    #   // Pass 1: A -> B
    #   for (long i = 1; i <= n-2; i++) {
    #     for (long j = 1; j <= n-2; j++) {
    #       B[i*n+j] = 0.2*(A[i*n+j] + A[i*n+j-1] + A[i*n+j+1] + A[(i-1)*n+j] + A[(i+1)*n+j]);
    #     }
    #   }
    #   // Pass 2: B -> A
    #   for (long i = 1; i <= n-2; i++) {
    #     for (long j = 1; j <= n-2; j++) {
    #       A[i*n+j] = 0.2*(B[i*n+j] + B[i*n+j-1] + B[i*n+j+1] + B[(i-1)*n+j] + B[(i+1)*n+j]);
    #     }
    #   }
    # }

    # We'll vectorize over j.
    # For a given i, we process j in vector chunks.
    # We need A[i][j], A[i][j-1], A[i][j+1], A[i-1][j], A[i+1][j]
    # Note: A[i][j-1] is offset by -1*8 bytes from A[i][j]
    #        A[i][j+1] is offset by +1*8 bytes
    #        A[i-1][j] is offset by -n*8 bytes
    #        A[i+1][j] is offset by +n*8 bytes

    # We need to handle the first and last elements of each row carefully
    # because of the j-1 and j+1 accesses.

    # Strategy:
    # For each row i (1 to n-2):
    #   Process j from 1 to n-2
    #   Use vector loads with appropriate offsets
    #   But we need to be careful at the boundaries

    # Let's use a scalar approach for the first and last elements of each row,
    # and vector for the middle. Or we can shift vectors.

    # Actually, let's think differently. For a row of n-2 interior elements:
    # We can load A[i][1..4], A[i][2..5], etc. but we need A[i][j-1] and A[i][j+1].
    # If we process 4 consecutive j values: j, j+1, j+2, j+3
    # We need A[i][j-1..j+4] which is 6 elements.

    # Alternative: use shifted loads.
    # Let base = A + i*n + 1 (start of interior row)
    # For j offset 0,1,2,3 (0-indexed within interior):
    #   A[i][j+1] = base[j]
    #   A[i][j]   = base[j-1] for j>=1, but for j=0, A[i][0] is boundary
    #   Hmm, this is getting complex.

    # Let me use a simpler scalar approach first, then optimize.
    # Actually, let's just do scalar for clarity since the problem doesn't require extreme optimization.

    # Wait, the problem says we may use SSE2/AVX/AVX2. Let's use scalar for safety and simplicity.

    # Let me restart with a clean scalar implementation.

    # for t in 0..tsteps-1:
    #   for i in 1..n-2:
    #     for j in 1..n-2:
    #       B[i*n+j] = 0.2*(A[i*n+j] + A[i*n+j-1] + A[i*n+j+1] + A[(i-1)*n+j] + A[(i+1)*n+j])
    #   for i in 1..n-2:
    #     for j in 1..n-2:
    #       A[i*n+j] = 0.2*(B[i*n+j] + B[i*n+j-1] + B[i*n+j+1] + B[(i-1)*n+j] + B[(i+1)*n+j])

    # Registers:
    # r11 = tsteps
    # r10 = n
    # r12 = A
    # r13 = B
    # r14 = n-2 (number of interior points per row)

    # We'll use:
    # r8 = current timestep counter
    # r9 = i (row)
    # rax = j (col)
    # rcx, rdx, rsi, rdi for temporary use

    xor    %r8, %r8
    .Ltloop:
        # Pass 1: A -> B
        # for i = 1 to n-2
        mov    $1, %r9
        .Li_loop1:
            # r9 = i
            # Compute base addresses
            # A_i   = A + i*n       -> r10*i
            # A_im1 = A + (i-1)*n   -> r10*(i-1)
            # A_ip1 = A + (i+1)*n   -> r10*(i+1)
            # B_i   = B + i*n       -> r10*i

            imul   %r10, %r9, %rax   # rax = i*n
            lea    (%r12,%rax), %rcx  # rcx = A + i*n (row i of A)
            lea    (%r12,%rax,-8*%r10), %rdx  # rdx = A + (i-1)*n
            lea    (%r12,%rax,8*%r10), %rsi   # rsi = A + (i+1)*n
            lea    (%r13,%rax), %rdi           # rdi = B + i*n

            # for j = 1 to n-2
            mov    $1, %rax
            .Lj_loop1:
                # rax = j
                # A[i][j]   = rcx + 8*j
                # A[i][j-1] = rcx + 8*(j-1)
                # A[i][j+1] = rcx + 8*(j+1)
                # A[i-1][j] = rdx + 8*j
                # A[i+1][j] = rsi + 8*j
                # B[i][j]   = rdi + 8*j

                # Load 5 doubles and compute
                # Use xmm for scalar doubles
                movsd 8*(%rcx,%rax,8), %xmm0  # A[i][j]
                movsd 8*(%rcx,%rax,8)-8, %xmm1 # A[i][j-1]
                movsd 8*(%rcx,%rax,8)+8, %xmm2 # A[i][j+1]
                movsd 8*(%rdx,%rax,8), %xmm3  # A[i-1][j]
                movsd 8*(%rsi,%rax,8), %xmm4  # A[i+1][j]

                addsd  %xmm1, %xmm0
                addsd  %xmm2, %xmm0
                addsd  %xmm3, %xmm0
                addsd  %xmm4, %xmm0

                # multiply by 0.2
                # Use a constant
                # Load 0.2
                movsd  .Lc0256(%rip), %xmm5
                mulsd  %xmm5, %xmm0

                movsd  %xmm0, 8*(%rdi,%rax,8)  # B[i][j]

                inc    %rax
                cmp    %r14, %rax
                jle    .Lj_loop1

            inc    %r9
            cmp    %r14, %r9
            jle    .Li_loop1

        # Pass 2: B -> A
        # for i = 1 to n-2
        mov    $1, %r9
        .Li_loop2:
            # r9 = i
            imul   %r10, %r9, %rax   # rax = i*n
            lea    (%r13,%rax), %rcx  # rcx = B + i*n (row i of B)
            lea    (%r13,%rax,-8*%r10), %rdx  # rdx = B + (i-1)*n
            lea    (%r13,%rax,8*%r10), %rsi   # rsi = B + (i+1)*n
            lea    (%r12,%rax), %rdi           # rdi = A + i*n

            # for j = 1 to n-2
            mov    $1, %rax
            .Lj_loop2:
                # rax = j
                movsd  8*(%rcx,%rax,8), %xmm0  # B[i][j]
                movsd  8*(%rcx,%rax,8)-8, %xmm1 # B[i][j-1]
                movsd  8*(%rcx,%rax,8)+8, %xmm2 # B[i][j+1]
                movsd  8*(%rdx,%rax,8), %xmm3  # B[i-1][j]
                movsd  8*(%rsi,%rax,8), %xmm4  # B[i+1][j]

                addsd  %xmm1, %xmm0
                addsd  %xmm2, %xmm0
                addsd  %xmm3, %xmm0
                addsd  %xmm4, %xmm0

                movsd  .Lc0256(%rip), %xmm5
                mulsd  %xmm5, %xmm0

                movsd  %xmm0, 8*(%rdi,%rax,8)  # A[i][j]

                inc    %rax
                cmp    %r14, %rax
                jle    .Lj_loop2

            inc    %r9
            cmp    %r14, %r9
            jle    .Li_loop2

        # Next timestep
        inc    %r8
        cmp    %r11, %r8
        jl     .Ltloop

.Ldone:
    # Restore callee-saved registers
    pop    %r9
    pop    %r8
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size jacobi2d, .-jacobi2d
