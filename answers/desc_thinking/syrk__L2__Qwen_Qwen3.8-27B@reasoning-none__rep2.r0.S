# x86-64 Linux System V ABI
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Registers on entry:
#   rdi = n
#   rsi = m
#   rdx = alpha
#   rcx = beta
#   r8  = C
#   r9  = A
#
# Uses SSE/AVX floating point. We'll use 256-bit AVX to process 4 doubles at a time.

.globl syrk
.type syrk, @function
syrk:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r10
    pushq   %r11

    # Save alpha and beta in XMM registers (they are in rdx, rcx)
    movsd   %rdx, %xmm0       # xmm0 = alpha
    movsd   %rcx, %xmm1       # xmm1 = beta

    # Save C and A pointers
    movq    %r8,  %r12        # r12 = C
    movq    %r9,  %r13        # r13 = A

    # n is in rdi, m is in rsi
    # We need to iterate i from 0 to n-1
    # For each i, iterate j from 0 to i
    # C[i][j] = alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k] + beta * C[i][j]

    # Since both C and A are in row-major, and we only update lower triangle,
    # let's use the standard loop structure.

    # Let's set up the outer loop counter
    xorl    %r15d, %r15d     # i = 0

.loop_i:
    # Check if i < n
    cmpq    %rdi, %r15
    jge     .done

    # For this i, we need to compute for j = 0, 1, ..., i
    # C[i][j] = alpha * dot(A[i], A[j]) + beta * C[i][j]

    # Set up j loop
    xorl    %r14d, %r14d     # j = 0

.loop_j:
    # Check if j <= i
    cmpq    %r15, %r14
    jg      .next_i

    # Compute dot product of A[i] and A[j]
    # A[i] is at A + i * m * 8
    # A[j] is at A + j * m * 8

    # Save base pointers
    movq    %r13, %r10       # r10 = base of A[i]
    movq    %r13, %r11       # r11 = base of A[j]

    # Compute offset for row i
    movq    %r15, %rax
    imulq   %rsi, %rax       # rax = i * m
    leaq    (,%rax,8), %rax  # rax = i * m * 8
    addq    %r13, %rax       # rax = A + i * m * 8

    # Compute offset for row j
    movq    %r14, %rax
    imulq   %rsi, %rax       # rax = j * m
    leaq    (,%rax,8), %rax  # rax = j * m * 8
    addq    %r13, %rax       # rax = A + j * m * 8

    movq    %rax, %r11       # r11 = A[j] base
    movq    %r10, %r10       # r10 = A[i] base (we'll recompute below)
    
    # Actually let me redo this more carefully
    # r10 will point to A[i], r11 will point to A[j]
    
    # Recompute A[i]
    movq    %r15, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    addq    %r13, %rax
    movq    %rax, %r10       # r10 = A[i]

    # Recompute A[j]
    movq    %r14, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    addq    %r13, %rax
    movq    %rax, %r11       # r11 = A[j]

    # Now compute dot product
    # We'll use AVX 256-bit to process 4 doubles at a time
    # Sum will be in xmm register, we'll use pairwise adds

    # Initialize sum registers
    xorps   %xmm2, %xmm2     # sum_lo = 0 (we'll use 128-bit for simplicity, or 256)
    xorps   %xmm3, %xmm3     # sum_hi = 0

    # Actually, let's use two 256-bit registers for the accumulation
    # But AVX 256-bit float add works on 4 doubles
    # Let's use ymm2 and ymm3? No, let's stick with xmm for simplicity
    # and do 4 at a time.

    # Let me use a simpler approach: accumulate in xmm registers, processing 2 doubles at a time
    # or just do it scalar-ish but vectorized.

    # Let's do: process m elements in chunks of 4 using AVX
    # But for the dot product, we can unroll by 4

    # Set up k loop counter
    xorl    %ebx, %ebx       # k = 0
    movq    %rsi, %rax       # rax = m (for comparison)

.dot_loop:
    # Check if k < m
    cmpq    %rax, %rbx
    jge     .dot_done

    # Load 4 doubles from A[i] and 4 from A[j] if possible
    # For simplicity and correctness, let's do 4 at a time but handle the tail
    # Actually, let's just do 2 at a time with SSE2 to keep it simple and correct

    # Load A[i][k] and A[i][k+1]
    movsd   (%r10, %rbx, 8), %xmm4     # A[i][k]
    movsd   8(%r10, %rbx, 8), %xmm5    # A[i][k+1] (may be out of bounds if m is odd, but m>=1)

    # Load A[j][k] and A[j][k+1]
    movsd   (%r11, %rbx, 8), %xmm6     # A[j][k]
    movsd   8(%r11, %rbx, 8), %xmm7    # A[j][k+1]

    # Multiply and accumulate
    # We need to be careful: if m is odd, the second element may be out of bounds
    # Let me handle this more carefully. Let's do one at a time or handle tail.

    # Actually, let me just do a simple loop processing one double at a time for correctness.
    # It's less optimal but correct.

    # Let me restart the dot product with a simpler scalar approach for correctness
    jmp .dot_loop_simple

.dot_loop_simple:
    # Simple scalar dot product
    xorps   %xmm2, %xmm2     # sum = 0

    xorl    %ebx, %ebx       # k = 0
    movq    %rsi, %rax       # rax = m

.dot_scalar:
    cmpq    %rax, %rbx
    jge     .dot_scalar_done

    # Load A[i][k] and A[j][k]
    movsd   (%r10, %rbx, 8), %xmm4     # A[i][k]
    movsd   (%r11, %rbx, 8), %xmm5     # A[j][k]

    # Multiply and add
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2

    incq    %rbx
    jmp     .dot_scalar

.dot_scalar_done:
    # xmm2 = sum = dot(A[i], A[j])

    # Now compute: C[i][j] = alpha * sum + beta * C[i][j]
    # C[i][j] is at C + i*n + j, which is C + (i*n + j) * 8

    movq    %r15, %rax
    imulq   %rdi, %rax       # rax = i * n
    addq    %r14, %rax       # rax = i * n + j
    shllq   $3, %rax         # rax = (i * n + j) * 8
    addq    %r12, %rax       # rax = &C[i][j]

    # Load C[i][j]
    movsd   (%rax), %xmm4

    # C[i][j] = alpha * sum + beta * C[i][j]
    # = alpha * xmm2 + beta * xmm4

    # temp = beta * C[i][j]
    mulsd   %xmm1, %xmm4     # xmm4 = beta * C[i][j]

    # alpha * sum
    mulsd   %xmm0, %xmm2     # xmm2 = alpha * sum

    # Add
    addsd   %xmm4, %xmm2     # xmm2 = alpha * sum + beta * C[i][j]

    # Store back to C[i][j]
    movsd   %xmm2, (%rax)

    # Next j
    incq    %r14
    jmp     .loop_j

.next_i:
    incq    %r15
    jmp     .loop_i

.done:
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size syrk, .-syrk
