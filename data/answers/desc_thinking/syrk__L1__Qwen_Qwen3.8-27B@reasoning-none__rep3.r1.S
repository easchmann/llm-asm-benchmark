# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# x86-64 System V ABI calling convention:
#   %rdi = n
#   %rsi = m
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rdx = C
#   %rcx = A

    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Save callee-saved GPRs
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    movq    %rsp, %rbp

    # Save callee-saved SSE registers
    movaps  %xmm6, -48(%rbp)
    movaps  %xmm7, -56(%rbp)
    movaps  %xmm14, -64(%rbp)
    movaps  %xmm15, -72(%rbp)

    # Save alpha and beta since we'll use them later
    movapd  %xmm0, -80(%rbp)   # alpha
    movapd  %xmm1, -88(%rbp)   # beta

    # Load parameters
    movq    %rdi, -96(%rbp)    # n
    movq    %rsi, -104(%rbp)   # m
    movq    %rdx, -112(%rbp)   # C
    movq    %rcx, -120(%rbp)   # A

    # Set up registers
    movq    -96(%rbp), %r12    # n
    movq    -104(%rbp), %r13   # m
    movq    -112(%rbp), %r14   # C
    movq    -120(%rbp), %r15   # A

    # Load alpha and beta into SSE registers for repeated use
    movapd  -80(%rbp), %xmm12  # alpha
    movapd  -88(%rbp), %xmm13  # beta

    # Check if n == 0 (though spec says n >= 1)
    cmpq    $0, %r12
    je      .Lsyrk_done

    # Outer loop: i = 0 to n-1
    xorq    %rax, %rax         # i = 0

.Lsyrk_outer:
    # Check if i >= n
    cmpq    %rax, %r12
    je      .Lsyrk_done

    # For row i, j goes from 0 to i
    xorq    %rbx, %rbx         # j = 0

    # Pre-compute i * m for A row pointer
    movq    %rax, %r11         # r11 = i
    mulq    %r13, %r11         # r11 = i * m
    addq    %r15, %r11         # r11 = &A[i, 0]

.Lsyrk_inner:
    # Check if j > i
    cmpq    %rax, %rbx
    ja      .Lsyrk_next_i

    # Compute dot product of A[i,:] and A[j,:], both length m
    # ptr_i = r11 = &A[i, 0]
    # ptr_j = &A[j, 0]

    # Compute ptr_j
    movq    %rbx, %r10         # r10 = j
    mulq    %r13, %r10         # r10 = j * m
    addq    %r15, %r10         # r10 = &A[j, 0]

    # Dot product: sum_{k=0}^{m-1} A[i,k] * A[j,k]
    # Use SSE2, process 2 doubles at a time
    xorpd   %xmm0, %xmm0       # accumulator low
    xorpd   %xmm1, %xmm1       # accumulator high (for packed operations)

    # We'll use packed SSE to process 2 elements at a time
    # m might be odd, so handle carefully
    movq    %r13, %r9          # r9 = m (remaining elements)

.Lsyrk_dot:
    # Check if any elements left
    cmpq    $0, %r9
    je      .Lsyrk_dot_done

    # Check if we can process 2 elements
    cmpq    $2, %r9
    jl      .Lsyrk_dot_odd     # only 1 element left

    # Load 2 doubles from A[i, :] at current offset
    # We track offset in xmm... let's use a counter
    # Actually, let me use a k counter in rdx
    # rdx = current k offset in doubles (0, 2, 4, ...)

    # Hmm, let me restructure. Let me use r8 as k counter (in elements)
    # r9 = m (total), r8 = current k
    # Wait, I need to be careful about register usage.

    # Let me restart the dot product section with clearer register usage:
    # r10 = &A[j,0], r11 = &A[i,0]
    # r9 = m (total elements)
    # Use r8 as current index (0 to m-1)
    # xmm0 = accumulator

    # Actually, let me just do a simple loop, one element at a time for clarity,
    # then optimize if needed. Since correctness is paramount:

    # Let me redo: use r8 as k counter from 0 to m-1
    xorq    %r8, %r8           # k = 0
    xorpd   %xmm0, %xmm0       # accumulator = 0.0

.Lsyrk_dot_loop:
    # Check if k >= m
    cmpq    %r13, %r8
    je      .Lsyrk_dot_done

    # Load A[i, k] and A[j, k]
    movsd   (%r11,%r8,8), %xmm1   # A[i,k]
    movsd   (%r10,%r8,8), %xmm2   # A[j,k]
    mulsd   %xmm2, %xmm1          # A[i,k] * A[j,k]
    addsd   %xmm1, %xmm0          # accumulate

    incq    %r8
    jmp     .Lsyrk_dot_loop

.Lsyrk_dot_done:
    # xmm0 contains the dot product sum
    # Now compute: C[i,j] = beta * C[i,j] + alpha * dot_product
    # C[i,j] is at C + (i*n + j) * 8

    # Compute index: i*n + j
    movq    %rax, %r11         # r11 = i
    mulq    %r12, %r11         # r11 = i * n
    addq    %rbx, %r11         # r11 = i * n + j
    leaq    (%r14,%r11,8), %r11  # r11 = &C[i,j]

    # Load C[i,j]
    movsd   (%r11), %xmm1
    # Multiply by beta
    mulsd   %xmm13, %xmm1     # beta * C[i,j]
    # Multiply dot product by alpha
    mulsd   %xmm12, %xmm0     # alpha * dot_product
    # Add
    addsd   %xmm1, %xmm0      # beta * C[i,j] + alpha * dot_product
    # Store back to C[i,j]
    movsd   %xmm0, (%r11)

    # Next j
    incq    %rbx
    jmp     .Lsyrk_inner

.Lsyrk_next_i:
    # Next i
    incq    %rax
    jmp     .Lsyrk_outer

.Lsyrk_done:
    # Restore callee-saved SSE registers
    movaps  -48(%rbp), %xmm6
    movaps  -56(%rbp), %xmm7
    movaps  -64(%rbp), %xmm14
    movaps  -72(%rbp), %xmm15

    # Restore callee-saved GPRs
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size syrk, .-syrk
