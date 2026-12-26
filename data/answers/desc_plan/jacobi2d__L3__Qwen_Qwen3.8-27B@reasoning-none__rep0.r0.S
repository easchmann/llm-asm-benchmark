# jacobi2d - AVX2 implementation
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# System V calling convention:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B

    .text
    .globl jacobi2d
    .type jacobi2d, @function

    # .data section for the 0.2 constant
    .data
    .align 8
    .LC0_2:
        .double 0.2

    .text

jacobi2d:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %rbp
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11

    # Set up arguments
    movq %rdx, %rbx      # %rbx = A base pointer
    movq %rcx, %r12      # %r12 = B base pointer
    movq %rdi, %rbp      # %rbp = tsteps (outer loop counter)
    movq %rsi, %r13      # %r13 = n (also used for stride computation)

    # Compute stride = n * 8
    movq %rsi, %r14
    salq $3, %r14        # %r14 = n * 8 (stride in bytes)

    # Load 0.2 into ymm15
    vmovsd .LC0_2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm15

    # Number of interior rows and columns: n - 2
    # We'll use a counter approach:
    #   Row loop: i from 1 to n-2 (inclusive), i.e., n-2 iterations
    #   Col loop: j from 1 to n-2 (inclusive), i.e., n-2 iterations per row

    # Initialize outer loop
    testq %rbp, %rbp
    jle .Lend            # If tsteps <= 0, nothing to do (though spec says >= 1)

.Louter:
    # ---- Pass 1: A -> B ----
    # For each interior row i (1 to n-2):
    #   For each interior col j (1 to n-2):
    #     B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])

    # Set up row pointers
    # Row 1 of A: A + 1*n*8
    movq %rbx, %r8       # source row base (A)
    addq %r14, %r8       # %r8 = A + stride (row 1)
    # Row 1 of B: B + 1*n*8
    movq %r12, %r9       # dest row base (B)
    addq %r14, %r9       # %r9 = B + stride (row 1)

    # Number of interior rows = n - 2
    # We need to iterate while i < n-1, i.e., for i = 1, 2, ..., n-2
    # Use a counter: rows_left = n - 2
    leaq -2(%r13), %r10  # %r10 = n - 2 (number of interior rows)

.Lrow_loop_A2B:
    # For this row, process columns j = 1 to n-2
    # Number of interior columns = n - 2 = %r10 (same as rows, since square)
    # We'll process in blocks of 4 where possible, then scalar tail.

    # Initialize column pointer
    # j = 1, so offset from row base is 8 bytes
    leaq 8(%r8), %rax    # %rax = source pointer to A[i][1]
    leaq 8(%r9), %r11    # %r11 = dest pointer to B[i][1]

    # Number of elements to process in this row = n - 2
    # How many full vector blocks of 4?
    # remaining = n - 2
    # vec_blocks = (n - 2) / 4  (integer division)
    # tail = (n - 2) % 4

    # Compute how many full 4-element blocks fit
    movq %r10, %rax_tmp  # Can't use %rax, it's our pointer. Use another reg.
    # Let me restructure: use %r15 for counting

    # Actually, let's use a simpler approach:
    # While there are at least 4 elements remaining starting from current position:
    #   Process 4 elements
    # Then handle the remainder (0-3 elements) scalars.

    # Remaining elements = n - 2 initially. After each vec block, subtract 4.
    # We can track: remaining = %r10 initially, but %r10 is reused for outer row count.
    # Let's use %r15 for the current column index or remaining count.

    # Better: Let's use a loop that checks if we can fit 4 more.
    # j starts at 1. We can do a vector op if j + 3 <= n - 2, i.e., j <= n - 5.
    # Since j is tracked via pointers, let's think in terms of elements remaining.

    # Let's use %r15 as the count of elements left in this row's interior.
    movq %r10, %r15      # %r15 = n - 2 (elements to process in this row)

.Lvec_loop_A2B:
    cmpq $4, %r15
    jl .Lscalar_tail_A2B # If fewer than 4 left, go to scalar tail

    # Process 4 elements vectorized
    # %rax points to A[i][j], %r11 points to B[i][j]
    # Load center: A[i][j..j+3]
    vmovupd (%rax), %ymm0
    # Load left: A[i][j-1..j+2]
    vmovupd -8(%rax), %ymm1
    # Load right: A[i][j+1..j+4]
    vmovupd 8(%rax), %ymm2
    # Load up: A[i-1][j..j+3]
    vmovupd -%r14(%rax), %ymm3
    # Load down: A[i+1][j..j+3]
    vmovupd %r14(%rax), %ymm4

    # Sum all five
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd %ymm15, %ymm0, %ymm0

    # Store to B[i][j..j+3]
    vmovupd %ymm0, (%r11)

    # Advance pointers by 32 bytes (4 doubles)
    addq $32, %rax
    addq $32, %r11

    # Decrease remaining count
    subq $4, %r15

    jmp .Lvec_loop_A2B

.Lscalar_tail_A2B:
    # Process remaining elements (0, 1, 2, or 3) scalars
    # %r15 = number of remaining elements
    # %rax = source pointer, %r11 = dest pointer
    testq %r15, %r15
    je .Lnext_row_A2B

.Lscalar_loop_A2B:
    # Compute B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])
    # %rax points to A[i][j]
    # Load center
    movsd (%rax), %xmm0
    # Load left
    movsd -8(%rax), %xmm1
    # Load right
    movsd 8(%rax), %xmm2
    # Load up
    movsd -%r14(%rax), %xmm3
    # Load down
    movsd %r14(%rax), %xmm4

    # Sum
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0

    # Multiply by 0.2
    mulsd .LC0_2(%rip), %xmm0

    # Store to B[i][j]
    movsd %xmm0, (%r11)

    # Advance
    addq $8, %rax
    addq $8, %r11
    decq %r15
    jne .Lscalar_loop_A2B

.Lnext_row_A2B:
    # Move to next row
    addq %r14, %r8
    addq %r14, %r9
    decq %r10
    jne .Lrow_loop_A2B

    # ---- Pass 2: B -> A ----
    # Same structure, but source is B and dest is A.

    # Reset row pointers
    movq %r12, %r8       # source row base (B)
    addq %r14, %r8       # %r8 = B + stride (row 1)
    movq %rbx, %r9       # dest row base (A)
    addq %r14, %r9       # %r9 = A + stride (row 1)

    # Reset row counter
    leaq -2(%r13), %r10  # %r10 = n - 2

.Lrow_loop_B2A:
    # Process interior columns for this row
    leaq 8(%r8), %rax    # %rax = source pointer to B[i][1]
    leaq 8(%r9), %r11    # %r11 = dest pointer to A[i][1]

    movq %r10, %r15      # %r15 = n - 2

.Lvec_loop_B2A:
    cmpq $4, %r15
    jl .Lscalar_tail_B2A

    # Process 4 elements vectorized
    vmovupd (%rax), %ymm0
    vmovupd -8(%rax), %ymm1
    vmovupd 8(%rax), %ymm2
    vmovupd -%r14(%rax), %ymm3
    vmovupd %r14(%rax), %ymm4

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0

    vmulpd %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%r11)

    addq $32, %rax
    addq $32, %r11
    subq $4, %r15

    jmp .Lvec_loop_B2A

.Lscalar_tail_B2A:
    testq %r15, %r15
    je .Lnext_row_B2A

.Lscalar_loop_B2A:
    movsd (%rax), %xmm0
    movsd -8(%rax), %xmm1
    movsd 8(%rax), %xmm2
    movsd -%r14(%rax), %xmm3
    movsd %r14(%rax), %xmm4

    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0

    mulsd .LC0_2(%rip), %xmm0

    movsd %xmm0, (%r11)

    addq $8, %rax
    addq $8, %r11
    decq %r15
    jne .Lscalar_loop_B2A

.Lnext_row_B2A:
    addq %r14, %r8
    addq %r14, %r9
    decq %r10
    jne .Lrow_loop_B2A

    # Decrement outer loop counter
    decq %rbp
    jne .Louter

.Lend:
    # Restore callee-saved registers
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %rbp
    popq %r12
    popq %rbx

    ret

    .size jacobi2d, .-jacobi2d
