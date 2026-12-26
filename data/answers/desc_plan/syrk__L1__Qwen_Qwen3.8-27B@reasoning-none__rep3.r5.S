/* 
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 * 
 * C is n x n, A is n x m, both row-major.
 * Updates lower triangle of C: C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
 * for j <= i.
 *
 * System V calling convention (x86-64 Linux):
 *   %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta, %r8 = C, %r9 = A
 */

    .section .text
    .globl syrk
    .type syrk, @function

syrk:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    # Load arguments into stable registers
    movq    %rdi, %r15      # r15 = n
    movq    %rsi, %r14      # r14 = m
    movq    %r8,  %r12      # r12 = C base pointer
    movq    %r9,  %r13      # r13 = A base pointer

    # Save alpha and beta in XMM registers
    # In System V ABI, alpha is in %xmm0, beta is in %xmm1
    movupd  %xmm0, %xmm2    # xmm2 = alpha
    movupd  %xmm1, %xmm3    # xmm3 = beta

    # Outer loop: i = 0 to n-1
    xorq    %rax, %rax      # rax = i (outer loop counter)

outer_loop:
    # Check if i >= n
    cmpq    %r15, %rax
    jge     .Ldone

    # rax = i
    # Compute base pointer for row i of A: A + i * m
    # offset = i * m, byte offset = i * m * 8
    movq    %rax, %rcx
    imulq   %r14, %rcx      # rcx = i * m
    leaq    (%r13, %rcx, 8), %r10   # r10 = pointer to A[i][0]

    # Compute base pointer for row i of C: C + i * n
    # offset = i * n, byte offset = i * n * 8
    movq    %rax, %rcx
    imulq   %r15, %rcx      # rcx = i * n
    leaq    (%r12, %rcx, 8), %r11   # r11 = pointer to C[i][0]

    # Inner loop: j = 0 to i
    xorq    %rbx, %rbx      # rbx = j (inner loop counter)

inner_loop:
    # Check if j > i
    cmpq    %rax, %rbx
    jg      .Lnext_i

    # rbx = j
    # Compute base pointer for row j of A: A + j * m
    movq    %rbx, %rcx
    imulq   %r14, %rcx      # rcx = j * m
    leaq    (%r13, %rcx, 8), %r14   # r14 = pointer to A[j][0]

    # r10 = A[i][0], r14 = A[j][0]
    # Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]

    # Initialize accumulator to zero
    pxor    %xmm0, %xmm0    # xmm0 = dot product accumulator

    # Vectorized dot product using SSE2
    # Process 2 doubles at a time
    # k = 0
    xorq    %rcx, %rcx      # rcx = k * 8 (byte offset into the rows)

dot_loop:
    # Check if we have 2 more elements to process
    # m * 8 - k * 8 >= 16, i.e., (m - k) >= 2
    # Equivalent to: k + 2 <= m
    cmpq    %r14, %rcx      # rcx = k*8, r14 = m
    # We need k*8 + 16 <= m*8, i.e., k*8 <= (m-2)*8
    # Let's compute remaining elements: m - k
    movq    %r14, %r15      # r15 = m (temporarily, careful! r15 holds n)
    # Actually, let's use a different approach
    # Compute remaining = m - k
    # k = rcx / 8, but rcx is byte offset. Let's track k separately.

    # Let me restructure: use rcx as byte offset, and compute k = rcx / 8
    # Simpler: just loop with k counter

    # Let me redo this with a proper k counter
    # I'll use %rcx as k (element index)

    # Let me restart the dot product section more carefully

    # Actually, let me just use a scalar loop for clarity and correctness
    # since the register management with vectorization is tricky here

    # Clear and redo:
    pxor    %xmm0, %xmm0    # accumulator
    xorq    %rcx, %rcx      # k = 0

dot_loop_scalar:
    # Check if k >= m
    cmpq    %r14, %rcx
    jge     .Ldot_done

    # Load A[i][k]: r10 + k*8
    leaq    (%r10, %rcx, 8), %rdx
    movsd   (%rdx), %xmm1   # xmm1 = A[i][k]

    # Load A[j][k]: r14 + k*8
    leaq    (%r14, %rcx, 8), %rdx
    movsd   (%rdx), %xmm4   # xmm4 = A[j][k]

    # Multiply and add to accumulator
    mulsd   %xmm4, %xmm1    # xmm1 = A[i][k] * A[j][k]
    addsd   %xmm1, %xmm0    # xmm0 += A[i][k] * A[j][k]

    incq    %rcx
    jmp     .Ldot_loop_scalar

.Ldot_done:
    # xmm0 = dot product
    # Compute C[i][j] = beta * C[i][j] + alpha * dot_product

    # Compute C[i][j] address: r11 + j*8
    leaq    (%r11, %rbx, 8), %rdx

    # Load C[i][j]
    movsd   (%rdx), %xmm1   # xmm1 = C[i][j]

    # C[i][j] = beta * C[i][j] + alpha * dot
    # xmm1 = beta * C[i][j]
    mulsd   %xmm3, %xmm1    # xmm1 = beta * C[i][j]

    # xmm4 = alpha * dot_product
    movupd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4    # xmm4 = alpha * dot_product

    # Add: xmm1 = beta * C[i][j] + alpha * dot_product
    addsd   %xmm4, %xmm1

    # Store back to C[i][j]
    movsd   %xmm1, (%rdx)

    # Next j
    incq    %rbx
    jmp     .Linner_loop

.Linner_loop:
    # Check if j > i
    cmpq    %rax, %rbx
    jg      .Lnext_i

    # rbx = j
    # Compute base pointer for row j of A: A + j * m
    movq    %rbx, %rcx
    imulq   %r14, %rcx      # rcx = j * m
    leaq    (%r13, %rcx, 8), %r14   # r14 = pointer to A[j][0]

    # r10 = A[i][0], r14 = A[j][0]
    # Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]

    # Initialize accumulator to zero
    pxor    %xmm0, %xmm0    # xmm0 = dot product accumulator
    xorq    %rcx, %rcx      # k = 0

.Ldot_loop_scalar:
    # Check if k >= m
    cmpq    %r14, %rcx
    jge     .Ldot_done

    # Load A[i][k]: r10 + k*8
    leaq    (%r10, %rcx, 8), %rdx
    movsd   (%rdx), %xmm1   # xmm1 = A[i][k]

    # Load A[j][k]: r14 + k*8
    leaq    (%r14, %rcx, 8), %rdx
    movsd   (%rdx), %xmm4   # xmm4 = A[j][k]

    # Multiply and add to accumulator
    mulsd   %xmm4, %xmm1    # xmm1 = A[i][k] * A[j][k]
    addsd   %xmm1, %xmm0    # xmm0 += A[i][k] * A[j][k]

    incq    %rcx
    jmp     .Ldot_loop_scalar

.Ldot_done:
    # xmm0 = dot product
    # Compute C[i][j] = beta * C[i][j] + alpha * dot_product

    # Compute C[i][j] address: r11 + j*8
    leaq    (%r11, %rbx, 8), %rdx

    # Load C[i][j]
    movsd   (%rdx), %xmm1   # xmm1 = C[i][j]

    # C[i][j] = beta * C[i][j] + alpha * dot
    # xmm1 = beta * C[i][j]
    mulsd   %xmm3, %xmm1    # xmm1 = beta * C[i][j]

    # xmm4 = alpha * dot_product
    movupd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4    # xmm4 = alpha * dot_product

    # Add: xmm1 = beta * C[i][j] + alpha * dot_product
    addsd   %xmm4, %xmm1

    # Store back to C[i][j]
    movsd   %xmm1, (%rdx)

    # Next j
    incq    %rbx
    jmp     .Linner_loop

.Lnext_i:
    # Next i
    incq    %rax
    jmp     .Louter_loop

.Louter_loop:
    # Check if i >= n
    cmpq    %r15, %rax
    jge     .Ldone

    # rax = i
    # Compute base pointer for row i of A: A + i * m
    movq    %rax, %rcx
    imulq   %r14, %rcx      # rcx = i * m
    leaq    (%r13, %rcx, 8), %r10   # r10 = pointer to A[i][0]

    # Compute base pointer for row i of C: C + i * n
    movq    %rax, %rcx
    imulq   %r15, %rcx      # rcx = i * n
    leaq    (%r12, %rcx, 8), %r11   # r11 = pointer to C[i][0]

    # Inner loop: j = 0 to i
    xorq    %rbx, %rbx      # rbx = j (inner loop counter)
    jmp     .Linner_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
