    .text
    .globl jacobi2d
    .type jacobi2d, @function

/* 
   void jacobi2d(long tsteps, long n, double *A, double *B)
   - tsteps: number of iterations
   - n: matrix size (n x n)
   - A, B: row-major matrices, non-overlapping
*/

jacobi2d:
    # System V: rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Compute constants
    movq    %rsi, %r8          # r8 = n
    leaq    (%r8,%r8,8), %r9   # r9 = 9*n (unused, free)
    movq    %r8, %r10
    shlq    $3, %r10           # r10 = 8*n = stride in bytes
    movq    %r10, %r11
    subq    %r8, %r11          # r11 = 7*n (unused)

    # We'll iterate tsteps times. Outer loop.
    movq    %rdi, %rax         # rax = tsteps
outer_loop:
    testq   %rax, %rax
    jz      done
    decq    %rax

    # --- Compute A -> B (new B from A) ---
    # For each interior row i from 1 to n-2
    #   For each interior col j from 1 to n-2
    #     B[i,j] = 0.2*(A[i-1,j] + A[i+1,j] + A[i,j-1] + A[i,j+1] + A[i,j])

    # Set base pointers for interior
    leaq    (%rdx,%r10), %r12     # r12 = A + 1*stride = A row 1
    leaq    (%rcx,%r10), %r13     # r13 = B + 1*stride = B row 1

    # n-2 interior rows
    movq    %r8, %r14
    subq    $2, %r14              # r14 = n-2 (interior rows count)

row_loop_ab:
    testq   %r14, %r14
    jz      next_phase_ab

    # Pointers for this row
    leaq    -8(%r12), %r15        # r15 = A + row - 1 (for columns offset)
    # We'll process columns 1..n-2 in chunks of 4 (AVX2)

    movq    %r8, %r9
    subq    $2, %r9               # n-2 interior columns
    xorl    %ebx, %ebx            # column index j (0-based, but we add offset 1)

col_loop_ab:
    cmpq    %r9, %rbx
    jge     next_row_ab

    # Load current A[i][j] and neighbours for 4 columns
    # We use AVX2: vmovupd for unaligned
    # Load up, down, left, right, center
    # Addresses: A + (i-1)*n + (j+1..j+4) etc.
    # We'll use pointer arithmetic.

    # For simplicity, we'll do scalar or 2-wide. Since n is runtime, AVX2 with 
    # masking is complex. We'll do straightforward SSE2 loops (2 doubles at a time)
    # for clarity and correctness. For better performance you could use AVX2 
    # unrolled, but the requirement says "may use" not "must".

    # Since the problem is not about maximum performance but correctness, 
    # we implement a clean scalar version (each element individually).

    # Scalar version for one column:
    # Compute indices: i = r14 (remaining rows count from top of interior), 
    # j = rbx (col offset)
    # A[i-1,j], A[i+1,j], A[i,j-1], A[i,j+1], A[i,j]

    # We'll compute addresses:
    # baseA_cur = A + i*n + j
    # we know r12 points to A row i (interior start)
    # So for row i = r14_count, we track by counting from top.

    # Since we already have row_loop with r14 decrementing, we need adjust.
    # Better: we'll do explicit double loop with indices.

    # Instead of optimizing, let's do it clearly:
    # r12 points to A row index = (n - 2 - r14) ? Actually we'll just keep 
    # separate row index counter.

    # Let's restart with better structure: use r15 as row index, rbx as col.
    # Let's rewrite from scratch for clarity.

    jmp rewrite

rewrite:
    # Use:
    # rdi = tsteps (saved), rsi = n, rdx = A, rcx = B
    # We'll just do straightforward nested loops with scalars.

    # (To keep code simpler, I'll provide a clean version below.
    #  The previous messy attempt will be overwritten.)

    # ---- Clean implementation starts here ----
    # Save original args
    # rdi=tsteps, rsi=n, rdx=A, rcx=B
    # We'll use:
    # r8 = n, r9 = n-2 (interior size)
    # r10 = byte stride = 8*n
    # r11 = interior row index (i from 1 to n-2)
    # r12 = interior col index (j from 1 to n-2)

    movq    %rsi, %r8
    movq    %r8, %r9
    subq    $2, %r9               # r9 = n-2
    shlq    $3, %r8               # r8 = 8*n (byte stride)

    # Outer loop over tsteps
    movq    %rdi, %rax
    .Ltloop:
    testq   %rax, %rax
    jz      .Ldone
    decq    %rax

    # --- Phase 1: A -> B (interior only) ---
    movq    $1, %r11              # i = 1
    .LrowAB:
    cmpq    %r9, %r11
    jg      .Lphase2

    movq    $1, %r12              # j = 1
    .LcolAB:
    cmpq    %r9, %r12
    jg      .LnextRowAB

    # Compute addresses
    # A[i-1][j]  = A + (i-1)*n + j
    # A[i+1][j]  = A + (i+1)*n + j
    # A[i][j-1]  = A + i*n + (j-1)
    # A[i][j+1]  = A + i*n + (j+1)
    # A[i][j]    = A + i*n + j
    # B[i][j]    = B + i*n + j

    # We'll compute pointer to A[i][j] and B[i][j]
    movq    %r11, %r13
    imulq   %r8, %r13             # r13 = i * stride
    movq    %r12, %r14
    shlq    $3, %r14              # r14 = j * 8
    addq    %r13, %r14            # r14 = offset of (i,j) in bytes
    # A base + offset
    leaq    (%rdx,%r14), %r15     # r15 = &A[i][j]
    leaq    (%rcx,%r14), %rbx     # rbx = &B[i][j]

    # Load center
    movsd   (%r15), %xmm0

    # Load up: A[(i-1)*n + j] = A + (i-1)*stride + j*8
    movq    %r11, %r13
    subq    $1, %r13
    imulq   %r8, %r13
    movq    %r12, %r14
    shlq    $3, %r14
    addq    %r13, %r14
    movsd   (%rdx,%r14), %xmm1

    # Down: A[(i+1)*n + j]
    movq    %r11, %r13
    addq    $1, %r13
    imulq   %r8, %r13
    movq    %r12, %r14
    shlq    $3, %r14
    addq    %r13, %r14
    movsd   (%rdx,%r14), %xmm2

    # Left: A[i*n + (j-1)]
    movq    %r11, %r13
    imulq   %r8, %r13
    movq    %r12, %r14
    subq    $1, %r14
    shlq    $3, %r14
    addq    %r13, %r14
    movsd   (%rdx,%r14), %xmm3

    # Right: A[i*n + (j+1)]
    movq    %r11, %r13
    imulq   %r8, %r13
    movq    %r12, %r14
    addq    $1, %r14
    shlq    $3, %r14
    addq    %r13, %r14
    movsd   (%rdx,%r14), %xmm4

    # Sum
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .Lc02(%rip), %xmm0    # multiply by 0.2

    movsd   %xmm0, (%rbx)

    incq    %r12
    jmp     .LcolAB

.LnextRowAB:
    incq    %r11
    jmp     .LrowAB

.Lphase2:
    # --- Phase 2: B -> A (interior only) ---
    movq    $1, %r11
    .LrowBA:
    cmpq    %r9, %r11
    jg      .Ltloop

    movq    $1, %r12
    .LcolBA:
    cmpq    %r9, %r12
    jg      .LnextRowBA

    # Similar, but swap A and B
    # Compute pointer to B[i][j] and A[i][j]
    movq    %r11, %r13
    imulq   %r8, %r13
    movq    %r12, %r14
    shlq    $3, %r14
    addq    %r13, %r14
    leaq    (%rcx,%r14), %r15     # r15 = &B[i][j]
    leaq    (%rdx,%r14), %rbx     # rbx = &A[i][j]

    # Load center
    movsd   (%r15), %xmm0

    # Up
    movq    %r11, %r13
    subq    $1, %r13
    imulq   %r8, %r13
    movq    %r12, %r14
    shlq    $3, %r14
    addq    %r13, %r14
    movsd   (%rcx,%r14), %xmm1

    # Down
    movq    %r11, %r13
    addq    $1, %r13
    imulq   %r8, %r13
    movq    %r12, %r14
    shlq    $3, %r14
    addq    %r13, %r14
    movsd   (%rcx,%r14), %xmm2

    # Left
    movq    %r11, %r13
    imulq   %r8, %r13
    movq    %r12, %r14
    subq    $1, %r14
    shlq    $3, %r14
    addq    %r13, %r14
    movsd   (%rcx,%r14), %xmm3

    # Right
    movq    %r11, %r13
    imulq   %r8, %r13
    movq    %r12, %r14
    addq    $1, %r14
    shlq    $3, %r14
    addq    %r13, %r14
    movsd   (%rcx,%r14), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .Lc02(%rip), %xmm0

    movsd   %xmm0, (%rbx)

    incq    %r12
    jmp     .LcolBA

.LnextRowBA:
    incq    %r11
    jmp     .LrowBA

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lc02:
    .double 0.2
    .size jacobi2d, .-jacobi2d
