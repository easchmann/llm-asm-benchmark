    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V x86-64 calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B
#
# The function iterates tsteps times. In each iteration:
#   1. For i = 1..n-2: B[i] = (A[i-1] + 2*A[i] + A[i+1]) / 4
#   2. For i = 1..n-2: A[i] = (B[i-1] + 2*B[i] + B[i+1]) / 4
#
# We use scalar SSE2 for clarity and correctness.

jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # If tsteps <= 0, just return (but problem says tsteps >= 1)
    cmpq    $0, %r12
    jle     .Ldone

    # Compute n-2 (the last interior index is n-2, we process indices 1 to n-2)
    # Number of interior elements = n - 2
    movq    %r13, %rbx
    subq    $2, %rbx        # rbx = n - 2 (number of interior elements)

    # If no interior elements, return
    cmpq    $0, %rbx
    jle     .Ldone

.Louter_loop:
    # ---- Pass 1: update B from A ----
    # For each interior index i (1 to n-2):
    #   B[i] = (A[i-1] + 2*A[i] + A[i+1]) / 4
    #   = 0.25 * (A[i-1] + A[i-1] + A[i] + A[i] + A[i+1] + A[i+1])
    #   But simpler: (A[i-1] + 2*A[i] + A[i+1]) * 0.25

    # We'll iterate over interior indices using a loop
    # Let's use a counter from 1 to n-2

    movq    $1, %rax        # rax = i (current index)
    movsd   $0.25, %xmm1    # constant 0.25

.Lpass1_loop:
    # Compute address A + i
    # A[i-1] = A + 8*(i-1) = A + 8*i - 8
    # A[i]   = A + 8*i
    # A[i+1] = A + 8*(i+1) = A + 8*i + 8

    # Load A[i-1]
    movq    %rax, %rcx
    leaq    -8(%r14), %rsi   # rsI = A - 8
    addq    %rcx, %rsi       # rsi = A + 8*i - 8 = A[i-1]
    movsd   (%rsi), %xmm0

    # Load A[i]
    leaq    8(%r14), %rcx    # rcx = A + 8
    addq    %rax, %rcx       # rcx = A + 8*i + 8 ... wait, that's A[i+1]
    # Let me redo:
    # A[i] = A + 8*i
    # So: leaq (%r14), %rcx; addq %rax, %rcx  would give A + 8*i if rax holds 8*i
    # But rax holds i, not 8*i. Let's use imul.

    # Let me restart this more carefully.

    # For index i (1-based interior index, 0-based array index is i):
    #   A[i-1] is at offset 8*(i-1) from A
    #   A[i]   is at offset 8*i from A
    #   A[i+1] is at offset 8*(i+1) from A

    # I'll compute offsets using imul.

    # Actually, let me just use simple pointer arithmetic with a loop that increments pointers.

    # Let me restructure: I'll use three pointers into A for the current triple,
    # and one pointer into B for the output.

    # Actually, the simplest scalar approach:
    # For i from 1 to n-2:
    #   load A[i-1], A[i], A[i+1]
    #   compute result
    #   store to B[i]

    # Let me use a while loop with explicit index.

    # I already have rax = i starting at 1.
    # Loop condition: i <= n-2, i.e., i <= rbx
    # But wait, I need to check the loop condition at the top.

    # Let me rewrite the pass1 loop properly.

    # First, let me set up pointers:
    # ptr_prev = A + 8*(i-1)
    # ptr_curr = A + 8*i
    # ptr_next = A + 8*(i+1)
    # ptr_out  = B + 8*i

    # For i=1:
    #   ptr_prev = A
    #   ptr_curr = A+8
    #   ptr_next = A+16
    #   ptr_out  = B+8

    # I'll use register-based pointers that increment by 8 each iteration.

    # Let me redo the outer loop structure with pointer-based inner loops.

    # Actually, let me just scrap the current approach and write it cleanly.

    # I'll restart the function body.

    # Let me just finish with a clean implementation. I'll use a different approach:
    # maintain pointers that walk through the arrays.

.Louter_loop:
    # Pass 1: B interior from A
    # ptr_a_prev = A (points to A[0])
    # ptr_a_curr = A + 8 (points to A[1])
    # ptr_a_next = A + 16 (points to A[2])
    # ptr_b_out  = B + 8 (points to B[1])

    leaq    (%r14), %rax        # rax = A
    leaq    8(%r14), %rbx       # rbx = A+8
    leaq    16(%r14), %r8       # r8  = A+16
    leaq    8(%r15), %r9        # r9  = B+8

    movq    %r13, %r10
    subq    $2, %r10            # r10 = n-2 (number of interior elements)

    movsd   $0.25, %xmm1        # constant 0.25

.Lpass1:
    # Load A[i-1], A[i], A[i+1]
    movsd   (%rax), %xmm0       # xmm0 = A[i-1]
    movsd   (%rbx), %xmm2       # xmm2 = A[i]
    movsd   (%r8), %xmm3        # xmm3 = A[i+1]

    # Compute: 0.25 * (A[i-1] + 2*A[i] + A[i+1])
    # = 0.25 * (xmm0 + xmm2 + xmm2 + xmm3)
    addsd   %xmm2, %xmm0        # xmm0 = A[i-1] + A[i]
    addsd   %xmm2, %xmm0        # xmm0 = A[i-1] + 2*A[i]
    addsd   %xmm3, %xmm0        # xmm0 = A[i-1] + 2*A[i] + A[i+1]
    mulsd   %xmm1, %xmm0        # xmm0 = 0.25 * (sum)

    # Store to B[i]
    movsd   %xmm0, (%r9)

    # Advance pointers
    addq    $8, %rax
    addq    $8, %rbx
    addq    $8, %r8
    addq    $8, %r9

    decq    %r10
    jnz     .Lpass1

    # Pass 2: A interior from B
    # Now swap roles: source is B, destination is A
    # ptr_b_prev = B (points to B[0])
    # ptr_b_curr = B + 8 (points to B[1])
    # ptr_b_next = B + 16 (points to B[2])
    # ptr_a_out  = A + 8 (points to A[1])

    leaq    (%r15), %rax        # rax = B
    leaq    8(%r15), %rbx       # rbx = B+8
    leaq    16(%r15), %r8       # r8  = B+16
    leaq    8(%r14), %r9        # r9  = A+8

    movq    %r13, %r10
    subq    $2, %r10            # r10 = n-2

.Lpass2:
    # Load B[i-1], B[i], B[i+1]
    movsd   (%rax), %xmm0       # xmm0 = B[i-1]
    movsd   (%rbx), %xmm2       # xmm2 = B[i]
    movsd   (%r8), %xmm3        # xmm3 = B[i+1]

    # Compute: 0.25 * (B[i-1] + 2*B[i] + B[i+1])
    addsd   %xmm2, %xmm0        # xmm0 = B[i-1] + B[i]
    addsd   %xmm2, %xmm0        # xmm0 = B[i-1] + 2*B[i]
    addsd   %xmm3, %xmm0        # xmm0 = B[i-1] + 2*B[i] + B[i+1]
    mulsd   %xmm1, %xmm0        # xmm0 = 0.25 * (sum)

    # Store to A[i]
    movsd   %xmm0, (%r9)

    # Advance pointers
    addq    $8, %rax
    addq    $8, %rbx
    addq    $8, %r8
    addq    $8, %r9

    decq    %r10
    jnz     .Lpass2

    # End of one Jacobi iteration
    decq    %r12
    jnz     .Louter_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi1d, .-jacobi1d
