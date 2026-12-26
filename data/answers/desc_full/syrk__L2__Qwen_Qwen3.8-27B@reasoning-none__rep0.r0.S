# x86-64 syrk for lower triangle: C = alpha * A * A^T + beta * C
# System V calling convention:
#   %rdi = n
#   %rsi = m
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rdx = C (double*)
#   %rcx = A (const double*)
#
# A is n x m row-major: A[i*m + j]
# C is n x n row-major: C[i*n + j]
# We update only j <= i (lower triangle including diagonal).
#
# For each i from 0 to n-1:
#   For each j from 0 to i:
#     sum = 0.0
#     for k from 0 to m-1:
#       sum += A[i*m + k] * A[j*m + k]
#     C[i*n + j] = alpha * sum + beta * C[i*n + j]
#
# We use AVX2 for vectorization where possible, but given the complexity
# and that sizes are runtime, we'll use a straightforward approach with
# scalar SSE2 for correctness and simplicity. For performance, we could
# use vectorized dot products, but let's start with a clean scalar version
# that is correct.

# Let's use SSE2 scalar operations for the dot product, and load/store C.

.text
.globl syrk
.type syrk, @function

syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = m
    movsd   %xmm0, (%rsp+16)   # save alpha
    movsd   %xmm1, (%rsp+24)   # save beta
    # %rdx = C pointer
    # %rcx = A pointer
    # Use r13, r14, r15 for loop variables

    # Load alpha and beta into XMM registers for use
    movsd   (%rsp+16), %xmm0   # xmm0 = alpha
    movsd   (%rsp+24), %xmm1   # xmm1 = beta

    # Outer loop: i from 0 to n-1
    # i is in r13
    movq    $0, %r13          # r13 = i
.Louter:
    cmpq    %rbx, %r13
    jge     .Lend_outer

    # For this i, we process j from 0 to i
    # For each j, compute dot product of row i and row j of A,
    # then update C[i*n + j]
    
    movq    %r13, %r14        # r14 = j (inner loop variable)
.Linner:
    cmpq    %r13, %r14
    jg      .Lnext_i

    # Compute dot product of A[i*m .. i*m+m-1] and A[j*m .. j*m+m-1]
    # Result in xmm2 (sum)
    xorps   %xmm2, %xmm2      # sum = 0
    movq    $0, %r15          # r15 = k
    
    # Compute base pointers
    # A_i = A + i*m
    # A_j = A + j*m
    imulq   %r12, %r13, %r15  # r15 = i * m  (but we need to save i)
    # Actually, let's compute properly:
    # We need: A_i = rcx + r13 * r12
    #          A_j = rcx + r14 * r12
    # Let me restructure:
    
    # Save i and j
    # i = r13, j = r14, m = r12
    # A_i_ptr = rcx + r13 * r12
    # A_j_ptr = rcx + r14 * r12
    
    # Use registers:
    # We'll use %r15 as k, and compute pointers in other regs
    
    # Let me use a different approach - compute offsets
    # offset_i = r13 * r12
    # offset_j = r14 * r12
    
    imulq   %r12, %r13, %r15  # r15 = i * m
    imulq   %r12, %r14, %rax  # rax = j * m
    
    # A_i = rcx + r15
    # A_j = rcx + rax
    leaq    (%rcx,%r15), %r15  # r15 = &A[i][0]
    leaq    (%rcx,%rax), %rax   # rax = &A[j][0]
    
    # Inner k loop
    xorl    %ecx, %ecx         # ecx = k (use ecx to avoid clobbering rcx)
    movq    %r12, %r8          # r8 = m (limit for k)
    
.Lk_loop:
    cmpl    %r8d, %ecx
    jge     .Lk_done
    
    # Load A_i[k] and A_j[k]
    movsd   8*(%r15,%rcx,1), %xmm3   # A_i[k]
    movsd   8*(%rax,%rcx,1), %xmm4   # A_j[k]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    
    incq    %rcx
    jmp     .Lk_loop

.Lk_done:
    # xmm2 = dot product
    # C[i*n + j] = alpha * xmm2 + beta * C[i*n + j]
    # C_ptr = rdx + r13 * rbx + r14
    imulq   %rbx, %r13, %r15  # r15 = i * n
    imulq   $1, %r14, %rax    # rax = j (just to have it, we can use r14 directly)
    
    # C_index = i*n + j = r15 + r14
    leaq    (%rdx,%r15,1), %r15
    leaq    (%r15,%r14,1), %r15
    
    # Load C[i*n+j]
    movsd   8*(%r15), %xmm3    # C[i*n+j]
    
    # Compute alpha * dot + beta * C
    mulsd   %xmm0, %xmm2       # alpha * dot
    mulsd   %xmm1, %xmm3       # beta * C
    addsd   %xmm3, %xmm2       # alpha*dot + beta*C
    
    # Store back to C[i*n+j]
    movsd   %xmm2, 8*(%r15)
    
    # Next j
    incq    %r14
    jmp     .Linner

.Lnext_i:
    # Next i
    incq    %r13
    jmp     .Louter

.Lend_outer:
    # Restore
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
