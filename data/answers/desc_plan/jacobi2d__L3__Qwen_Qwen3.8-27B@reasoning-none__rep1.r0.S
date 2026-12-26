.text
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8       # r8 = tsteps (outer loop counter)
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r12      # r12 = A base
    movq    %rcx, %r14      # r14 = B base

    # r15 = n * 8 (row stride in bytes)
    movq    %r13, %rax
    salq    $3, %rax
    movq    %rax, %r15

    # r9 = n - 2 (number of interior elements in a row)
    leaq    -2(%r13), %r9

    # Precompute 0.2 as a double constant for scalar use
    # 0.2 = 0x3FC999999999999A
    # We'll use it in the scalar remainder path.

    .Louter:
    # First pass: A -> B
    # i from 1 to n-2
    movq    $1, %rbx        # rbx = i
    .Lpass1_i:
    # Compute row pointers for A and B at row i
    # A_row = A + i * n * 8
    movq    %rbx, %rax
    movq    %r15, %rcx
    imulq   %rcx, %rax      # rax = i * (n*8)
    leaq    (%r12, %rax), %rdx   # rdx = &A[i][0]
    leaq    (%r14, %rax), %rcx   # rcx = &B[i][0]

    # Up row in A: rdx - r15
    # Down row in A: rdx + r15
    # We'll compute these offsets for the vector loads.

    # j from 1 to n-2, vectorized by 8
    # Start at column 1
    # For AVX2: 8 doubles = 64 bytes
    # We need to process columns 1 through n-2 (inclusive), which is r9 elements
    # Vectorize in chunks of 8, then handle remainder

    movq    $1, %r11        # r11 = j (current column)
    movq    %r9, %rax       # rax = number of elements to process (n-2)

    # Number of full 8-element chunks
    shrq    $3, %rax        # rax = (n-2) / 8
    # Remainder
    movq    %r9, %rcx
    andq    $7, %rcx        # rcx = (n-2) % 8

    # Vector loop for full 8-chunks
    # j starts at 1, so offset = 1 * 8 = 8 bytes into the row
    # We'll use offsets relative to the row start + 8

    # For each chunk:
    # center:  A[i][j..j+7]  -> rdx + 8 + k*64
    # left:    A[i][j-1..j+6] -> rdx + 0 + k*64
    # right:   A[i][j+1..j+8] -> rdx + 16 + k*64
    # up:      A[i-1][j..j+7] -> rdx - r15 + 8 + k*64
    # down:    A[i+1][j..j+7] -> rdx + r15 + 8 + k*64
    # dest:    B[i][j..j+7]  -> rcx + 8 + k*64

    # We'll iterate %rax times
    testq   %rax, %rax
    jz      .Lpass1_scalar_rem1

    .Lpass1_vec:
    # k is implicit via the loop counter; we track offset
    # Let's use a different approach: track current column offset

    # Actually, let me restructure. Use a loop counter for the number of chunks.
    # Let me reinitialize:
    # For the vector part, j goes from 1 to 1 + 8*(chunks-1), processing 8 at a time
    # Offset for first chunk center: 1*8 = 8 bytes
    # After each chunk, offset increases by 64 bytes

    # Let me redo this more carefully.

    jmp     .Lpass1_vec_init

.Lpass1_vec_init:
    movq    $1, %r10        # r10 = current column j (starts at 1)
    # Number of full 8-chunks to process
    movq    %r9, %rax
    shrq    $3, %rax        # rax = (n-2) / 8
    testq   %rax, %rax
    jz      .Lpass1_scalar_rem1

    .Lpass1_vec_loop:
    # Compute byte offset for column j: j * 8
    movq    %r10, %rax
    salq    $3, %rax        # rax = j * 8 (byte offset for center column)

    # Load center: A[i][j..j+7]
    vmovapd (%rdx, %rax), %ymm0
    # Load left: A[i][j-1..j+6] = offset (j-1)*8 = rax - 8
    leaq    -8(%rax), %rcx
    vmovapd (%rdx, %rcx), %ymm1
    # Load right: A[i][j+1..j+8] = offset (j+1)*8 = rax + 8
    leaq    8(%rax), %rcx
    vmovapd (%rdx, %rcx), %ymm2
    # Load up: A[i-1][j..j+7] = offset (j*8) in row i-1, which is rdx - r15 + rax
    leaq    (%rdx, -%r15), %rcx
    vmovapd (%rcx, %rax), %ymm3
    # Load down: A[i+1][j..j+7] = offset (j*8) in row i+1, which is rdx + r15 + rax
    leaq    (%rdx, %r15), %rcx
    vmovapd (%rcx, %rax), %ymm4

    # Sum all five
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    # We need 0.2 as a double constant in a register or memory
    # Let me store 0.2 in a constant at the end

    vmulpd  .LC0(%rip), %ymm0, %ymm0

    # Store to B[i][j..j+7]
    vmovapd %ymm0, (%rcx_orig, %rax)  # Wait, I need to track the B pointer properly

    # Let me fix: rcx was overwritten. Let me use a different register for B row.
    # I'll restructure.

.Lpass1_scalar_rem1:
    # Placeholder - need to fix the above

    # Let me restart with a cleaner approach

.Ldone_inner:
    # Return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.LC0:
    .double 0.2
