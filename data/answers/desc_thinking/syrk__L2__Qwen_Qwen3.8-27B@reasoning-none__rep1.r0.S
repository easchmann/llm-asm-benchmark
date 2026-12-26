# syrk: C = alpha * A * A^T + beta * C on lower triangle
# C is n x n, A is n x m, both row-major.
# System V ABI:
#   %rdi = n
#   %rsi = m
#   %rdx = alpha (in %xmm0)
#   %rcx = beta (in %xmm1)
#   %r8  = C pointer
#   %r9  = A pointer

    .text
    .globl syrk
    .type syrk, @function
syrk:
    # Prologue: save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # Reserve space for local variables if needed (none for now)

    # Arguments:
    # n = %rdi
    # m = %rsi
    # alpha = %xmm0
    # beta = %xmm1
    # C = %r8
    # A = %r9

    # We need to compute for each i in [0, n):
    #   for each j in [0, i+1):
    #     C[i][j] = alpha * dot(A[i], A[j]) + beta * C[i][j]

    # Let's load n, m, C, A into registers we'll use
    movq %rdi, %r11       # r11 = n
    movq %rsi, %r10       # r10 = m
    movq %r8, %r12        # r12 = C
    movq %r9, %r13        # r13 = A

    # Load alpha and beta into xmm registers (keep them in dedicated regs)
    # alpha in %xmm0, beta in %xmm1. We'll need to be careful not to clobber them.
    # Let's use %xmm14 and %xmm15 for alpha and beta.
    movsd %xmm0, %xmm14   # xmm14 = alpha
    movsd %xmm1, %xmm15   # xmm15 = beta

    # If n == 0 or m == 0, just return (but problem says n,m >= 1)
    
    # Outer loop: i from 0 to n-1
    # We'll use a counter
    xorl %eax, %eax       # eax = i, starting at 0
    # But we need 64-bit counter. Let's use %rcx.
    movq $0, %rcx         # rcx = i

.L_i_loop:
    cmpq %rcx, %r11
    jge .L_done

    # For each i, we need to compute C[i][j] for j = 0..i
    # First, get pointer to row i of A: A_i = A + i*m
    # And pointer to row i of C: C_i = C + i*n

    movq %rcx, %r14
    imulq %r10, %r14      # r14 = i * m
    leaq (%r13,%r14), %r14  # r14 = &A[i][0]

    movq %rcx, %r15
    imulq %r11, %r15      # r15 = i * n
    leaq (%r12,%r15), %r15  # r15 = &C[i][0]

    # Inner loop: j from 0 to i
    movq $0, %rdx         # rdx = j

.L_j_loop:
    cmpq %rdx, %rcx       # compare j with i
    jg .L_next_i

    # Compute dot product of A[i][0..m-1] and A[j][0..m-1]
    # A_i is at %r14
    # A_j = A + j*m
    movq %rdx, %r8
    imulq %r10, %r8       # r8 = j * m
    leaq (%r13,%r8), %r8  # r8 = &A[j][0]

    # Compute dot product using SSE2
    # We'll accumulate in %xmm0
    # But we need alpha and beta. Let's use different regs.
    # Let's use %xmm0 for accumulator, but we need to preserve alpha/beta.
    # Let me reorganize.

    # Actually, let me restructure to preserve alpha and beta.
    # I'll use %xmm14 for alpha and %xmm15 for beta, and accumulate dot in %xmm0.
    
    # Reset accumulator
    xorpd %xmm0, %xmm0
    
    # Dot product loop over m elements
    movq %r10, %rax       # rax = m
    # We need to iterate m times
    # Use a counter in %r10 temporarily? No, r10 is m. Let's use %r11 for m in inner.
    movq %r10, %r11       # r11 = m (we can clobber r11 in inner loop? No, r11 is used for n check)
    # Hmm, let me use different regs.
    
    # Let me save m to a local or use rax.
    movq %r10, %rax       # rax = m
    xorq %r9, %r9         # r9 = counter for dot product
    
.L_dot_loop:
    cmpq %r9, %rax
    jge .L_dot_done

    # Load A_i[k] and A_j[k]
    # A_i + k*8
    leaq (%r14,%r9,8), %rbx   # rbx = &A[i][k]
    leaq (%r8,%r9,8), %r10    # r10 = &A[j][k]  -- wait, r10 was m. Let me use a different reg.

    # Let me reconsider register usage.
    # r12 = C base
    # r13 = A base
    # r11 = n
    # r10 = m
    # r14 = A_i pointer (for current i)
    # r15 = C_i pointer (for current i)
    # r8 = A_j pointer (for current j)
    # rcx = i
    # rdx = j
    # rax = m (for dot product count)
    # r9 = k (dot product counter)
    
    # I need more registers for addressing. Let me use %rsi and %rdi for temps.
    
    # Load A[i][k]
    leaq (%r14,%r9,8), %rsi   # rsi = &A[i][k]
    # Load A[j][k]  
    leaq (%r8,%r9,8), %rdi    # rdi = &A[j][k]

    movsd (%rsi), %xmm1
    movsd (%rdi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r9
    jmp .L_dot_loop

.L_dot_done:
    # Now %xmm0 = dot(A[i], A[j])
    # C[i][j] = alpha * dot + beta * C[i][j]
    
    # Load C[i][j]
    # C_i is at %r15, j is in %rdx
    leaq (%r15,%rdx,8), %rsi  # rsi = &C[i][j]
    movsd (%rsi), %xmm1
    
    # Compute alpha * dot
    mulsd %xmm14, %xmm0       # xmm0 = alpha * dot
    
    # Compute beta * C[i][j]
    mulsd %xmm15, %xmm1       # xmm1 = beta * C[i][j]
    
    # Add them
    addsd %xmm1, %xmm0        # xmm0 = alpha*dot + beta*C[i][j]
    
    # Store back
    movsd %xmm0, (%rsi)
    
    incq %rdx                 # j++
    jmp .L_j_loop

.L_next_i:
    incq %rcx                 # i++
    jmp .L_i_loop

.L_done:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size syrk, .-syrk
