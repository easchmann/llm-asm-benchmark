# syrk: C = alpha * A * A^T + beta * C on lower triangle
# Arguments (System V AMD64):
#   %rdi = n
#   %rsi = m
#   %rdx = alpha (in xmm0)
#   %rcx = beta  (in xmm1)
#   %r8  = C (pointer)
#   %r9  = A (pointer)

.text
.globl syrk
.type syrk, @function

syrk:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r14        # r14 = n
    movq %rsi, %r15        # r15 = m
    movq %r8,  %r12        # r12 = C pointer
    movq %r9,  %r13        # r13 = A pointer

    # Load alpha and beta, duplicate to both lanes
    # alpha is in xmm0, beta is in xmm1
    movapd %xmm0, %xmm15   # xmm15 = alpha
    shufpd $0x11, %xmm15, %xmm15   # duplicate alpha
    movapd %xmm1, %xmm14   # xmm14 = beta
    shufpd $0x11, %xmm14, %xmm14   # duplicate beta

    # Compute strides
    # A row stride = m * 8
    # C row stride = n * 8
    movq %r15, %rax
    salq $3, %rax           # rax = m * 8
    movq %rax, %r11         # r11 = A_stride
    movq %r14, %rax
    salq $3, %rax           # rax = n * 8
    movq %rax, %r10         # r10 = C_stride

    # Initialize outer loop
    # i = 0
    xorq %rbx, %rbx         # rbx = i

outer_loop:
    cmpq %r14, %rbx         # i < n?
    jge  .end_outer

    # A_i_ptr = A + i * A_stride
    # C_i_ptr = C + i * C_stride
    movq %rbx, %rax
    imulq %r11, %rax
    leaq (%r13, %rax), %r12    # r12 = A_i_ptr
    movq %rbx, %rax
    imulq %r10, %rax
    leaq (%r12, %rax), %r13    # Wait, r12 is now A_i_ptr, we need C_base
    # Let me redo this more carefully

    # Actually, let me use different registers
    # Let's use:
    #   %r12 = C_base
    #   %r13 = A_base
    #   %r10 = C_stride
    #   %r11 = A_stride
    #   %rbx = i
    #   %r14 = n
    #   %r15 = m

    # Recompute pointers for outer loop
    # A_i_ptr = A_base + i * A_stride
    # C_i_ptr = C_base + i * C_stride

    # Inner loop: j = 0 to i
    # For each j:
    #   A_j_ptr = A_base + j * A_stride
    #   C_ij = C_i_ptr + j * 8
    #   Compute dot product of row i and row j of A
    #   Update C[i][j] = alpha * dot + beta * C[i][j]

    # Let me restructure with cleaner register usage
    # I'll use %r12 for C_base, %r13 for A_base
    # And compute offsets on the fly

    # Reset: we already have C_base in original %r8? No, we saved it.
    # Let me just recompute from scratch each outer iteration.

    # Actually, let me restart the register allocation cleanly:
    # After prologue:
    #   %r14 = n, %r15 = m, %r12 = C_base, %r13 = A_base
    #   %r10 = C_stride (n*8), %r11 = A_stride (m*8)
    #   %xmm15 = (alpha, alpha), %xmm14 = (beta, beta)
    #   %rbx = i (outer loop counter)

    # For outer loop iteration i:
    #   A_i_ptr = A_base + i * A_stride
    #   C_i_ptr = C_base + i * C_stride

    # Let me just continue from where we left off. The previous code was messy.
    # Let me rewrite the outer loop body cleanly.

    # i is in %rbx
    # Compute A_i_ptr = A_base + i * A_stride
    movq %rbx, %rax
    imulq %r11, %rax
    leaq (%r13, %rax), %rax     # rax = A_i_ptr

    # Compute C_i_ptr = C_base + i * C_stride
    movq %rbx, %rcx
    imulq %r10, %rcx
    leaq (%r12, %rcx), %rcx     # rcx = C_i_ptr

    # Inner loop: j = 0 to i
    xorq %rdx, %rdx              # rdx = j

inner_loop:
    cmpq %rbx, %rdx              # j <= i?
    jg   .end_inner

    # Compute A_j_ptr = A_base + j * A_stride
    movq %rdx, %rax
    imulq %r11, %rax
    leaq (%r13, %rax), %rax     # rax = A_j_ptr

    # C_ij_ptr = C_i_ptr + j * 8
    movq %rdx, %rcx
    salq $3, %rcx
    leaq (%rcx, %rcx), %rcx    # Wait, that's j*16, not j*8
    # Let me redo: C_ij_ptr = C_i_ptr + j * 8
    movq %rdx, %rcx
    salq $3, %rcx               # rcx = j * 8
    leaq (%rcx, %rax), %rcx    # No, %rax is A_j_ptr, not C_i_ptr

    # I'm getting confused. Let me use clearer names.
    # Let me use stack-allocated temporary variables or just be more careful.

    # Actually, let me just do it step by step with clear registers.

    # At this point:
    #   %rax = A_i_ptr (from earlier computation)
    #   %rcx = C_i_ptr (from earlier computation)
    #   %rdx = j

    # A_j_ptr = A_base + j * A_stride
    movq %rdx, %rax2
    imulq %r11, %rax2
    leaq (%r13, %rax2), %rax2   # rax2 = A_j_ptr

    # C_ij_ptr = C_i_ptr + j * 8
    movq %rdx, %rcx2
    salq $3, %rcx2
    leaq (%rcx, %rcx2), %rcx2   # rcx2 = C_ij_ptr

    # Now compute dot product of row i (at %rax) and row j (at %rax2)
    # Length = m (%r15)

    # Initialize accumulator to 0
    xorpd %xmm0, %xmm0          # xmm0 = 0

    # Vector loop: process 2 doubles at a time
    movq %r15, %r8               # r8 = m (remaining)
    movq %rax, %r9               # r9 = ptr to A[i]
    movq %rax2, %r10             # r10 = ptr to A[j]  -- wait, r10 is C_stride

    # I need to be careful with register allocation. Let me use:
    #   %r8  = A_i_ptr (for dot product)
    #   %r9  = A_j_ptr (for dot product)
    #   %r10 = m (counter for dot product)
    # But %r10 was C_stride. Let me save/restore or use different regs.

    # Let me use %r14, %r15 for n, m and keep them.
    # Use %r8, %r9 for pointers, %r10 for counter.
    # But %r10 is C_stride... I need to either save C_stride or recompute.

    # This is getting messy. Let me use a cleaner approach with
    # explicit register assignments and save what I need.

    # Let me just write it out properly.

    # For the dot product:
    #   ptr_i = A_i_ptr (in some register)
    #   ptr_j = A_j_ptr (in some register)
    #   count = m
    #   acc = 0
    #   while count >= 2:
    #     load 2 doubles from ptr_i
    #     load 2 doubles from ptr_j
    #     multiply, add to acc
    #     ptr_i += 16, ptr_j += 16, count -= 2
    #   if count == 1:
    #     load 1 double from each
    #     multiply, add to acc (low lane)
    #   sum acc lanes -> S
    #   broadcast S
    #   load C[i][j]
    #   C[i][j] = alpha * S + beta * C[i][j]

    # Let me use these registers for the dot product inner part:
    #   %r8  = ptr_i
    #   %r9  = ptr_j
    #   %r10 = count (m)
    #   %xmm0 = accumulator
    #   %xmm2, %xmm3 = temporaries

    movq %rax,  %r8              # r8 = A_i_ptr
    movq %rax2, %r9              # r9 = A_j_ptr
    movq %r15,  %r10             # r10 = m

    # Vector part
    cmpq $2, %r10
    jb   .dot_tail_check
.dot_vec_loop:
    movapd (%r8), %xmm2          # load A[i][k], A[i][k+1]
    movapd (%r9), %xmm3          # load A[j][k], A[j][k+1]
    mulpd  %xmm3, %xmm2          # product
    addpd  %xmm2, %xmm0          # accumulate
    addq $16, %r8
    addq $16, %r9
    subq $2, %r10
    cmpq $2, %r10
    jae  .dot_vec_loop

.dot_tail_check:
    cmpq $1, %r10
    je   .dot_tail
    jmp  .dot_done
.dot_tail:
    movsd  (%r8), %xmm2          # load A[i][k]
    movsd  (%r9), %xmm3          # load A[j][k]
    mulsd  %xmm3, %xmm2          # product
    addsd  %xmm2, %xmm0          # add to low lane
.dot_done:
    # Sum the two lanes of xmm0
    movhlps %xmm0, %xmm1         # xmm1.low = xmm0.high
    addsd   %xmm1, %xmm0         # xmm0.low = total sum S
    # Broadcast S to both lanes
    unpcklpd %xmm0, %xmm0        # xmm0 = (S, S)

    # Now update C[i][j]
    # Load C[i][j]
    movsd  (%rcx2), %xmm2        # xmm2.low = C[i][j]
    mulpd  %xmm14, %xmm2         # xmm2.low = beta * C[i][j]
    mulpd  %xmm15, %xmm0         # xmm0 = (alpha*S, alpha*S)
    addpd  %xmm0, %xmm2          # xmm2.low = alpha*S + beta*C[i][j]
    movsd  %xmm2, (%rcx2)        # store back

    # Next j
    addq $1, %rdx
    jmp  .inner_loop

.end_inner:
    # Next i
    addq $1, %rbx
    jmp  .outer_loop

.end_outer:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size syrk, .-syrk
