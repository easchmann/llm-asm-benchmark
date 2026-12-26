# syrk: C = alpha * A * A^T + beta * C on lower triangle
# Arguments (System V AMD64):
#   %rdi = n
#   %rsi = m
#   %xmm0 = alpha
#   %xmm1 = beta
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
    pushq %r11

    # Save arguments
    movq %rdi, %r14        # r14 = n
    movq %rsi, %r15        # r15 = m
    movq %r8,  %r12        # r12 = C pointer
    movq %r9,  %r13        # r13 = A pointer

    # Load alpha and beta, duplicate to both lanes
    # alpha is in xmm0, beta is in xmm1
    movapd %xmm0, %xmm15   # xmm15 = alpha
    shufpd $0x11, %xmm15, %xmm15   # duplicate alpha: (alpha, alpha)
    movapd %xmm1, %xmm14   # xmm14 = beta
    shufpd $0x11, %xmm14, %xmm14   # duplicate beta: (beta, beta)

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

.L_outer_loop:
    cmpq %r14, %rbx         # i < n?
    jge  .L_end_outer

    # Compute A_i_ptr = A_base + i * A_stride
    movq %rbx, %rax
    imulq %r11, %rax
    leaq (%r13, %rax), %r8      # r8 = A_i_ptr

    # Compute C_i_ptr = C_base + i * C_stride
    movq %rbx, %rcx
    imulq %r10, %rcx
    leaq (%r12, %rcx), %rcx     # rcx = C_i_ptr

    # Inner loop: j = 0 to i
    xorq %rdx, %rdx              # rdx = j

.L_inner_loop:
    cmpq %rbx, %rdx              # j <= i?
    jg   .L_end_inner

    # Compute A_j_ptr = A_base + j * A_stride
    movq %rdx, %rax
    imulq %r11, %rax
    leaq (%r13, %rax), %r9      # r9 = A_j_ptr

    # C_ij_ptr = C_i_ptr + j * 8
    movq %rdx, %rax
    salq $3, %rax
    leaq (%rcx, %rax), %rax    # rax = C_ij_ptr

    # Now compute dot product of row i (at %r8) and row j (at %r9)
    # Length = m (%r15)

    # Initialize accumulator to 0
    xorpd %xmm0, %xmm0          # xmm0 = 0

    # Vector loop: process 2 doubles at a time
    movq %r15, %r10             # r10 = m (remaining)

    cmpq $2, %r10
    jb   .L_dot_tail_check

.L_dot_vec_loop:
    movapd (%r8), %xmm2         # load A[i][k], A[i][k+1]
    movapd (%r9), %xmm3         # load A[j][k], A[j][k+1]
    mulpd  %xmm3, %xmm2         # product
    addpd  %xmm2, %xmm0         # accumulate
    addq $16, %r8
    addq $16, %r9
    subq $2, %r10
    cmpq $2, %r10
    jae  .L_dot_vec_loop

.L_dot_tail_check:
    cmpq $1, %r10
    je   .L_dot_tail
    jmp  .L_dot_done

.L_dot_tail:
    movsd  (%r8), %xmm2         # load A[i][k]
    movsd  (%r9), %xmm3         # load A[j][k]
    mulsd  %xmm3, %xmm2         # product
    addsd  %xmm2, %xmm0         # add to low lane

.L_dot_done:
    # Sum the two lanes of xmm0
    movhlps %xmm0, %xmm1        # xmm1.low = xmm0.high
    addsd   %xmm1, %xmm0        # xmm0.low = total sum S
    # Broadcast S to both lanes
    unpcklpd %xmm0, %xmm0       # xmm0 = (S, S)

    # Now update C[i][j]
    # Load C[i][j] from C_ij_ptr (in %rax)
    movsd  (%rax), %xmm2        # xmm2.low = C[i][j]
    mulpd  %xmm14, %xmm2        # xmm2.low = beta * C[i][j]
    mulpd  %xmm15, %xmm0        # xmm0 = (alpha*S, alpha*S)
    addpd  %xmm0, %xmm2         # xmm2.low = alpha*S + beta*C[i][j]
    movsd  %xmm2, (%rax)        # store back

    # Next j
    addq $1, %rdx
    jmp  .L_inner_loop

.L_end_inner:
    # Next i
    addq $1, %rbx
    jmp  .L_outer_loop

.L_end_outer:
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size syrk, .-syrk
