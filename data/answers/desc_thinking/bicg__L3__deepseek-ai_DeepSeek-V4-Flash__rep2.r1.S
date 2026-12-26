    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A (n x m, row-major)
    # rcx = s (output, length m)
    # r8  = q (output, length n)
    # r9  = p (input, length m)
    # 8(%rsp) = r (input, length n)

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load r pointer into r10
    movq 8(%rsp), %r10   # r pointer

    # ---- Compute s (transpose multiply): s[j] = sum_{i=0}^{n-1} A[i*m+j] * r[i] ----
    xor  %r12, %r12       # j = 0 (callee-saved)
.Ls_loop_j:
    xorpd %xmm0, %xmm0    # sum = 0.0
    xor  %r13, %r13       # i = 0 (callee-saved)
.Ls_loop_i:
    # Address = A + i*m*8 + j*8
    movq %r13, %rax       # i
    imulq %rdi, %rax      # i*m
    shlq $3, %rax         # i*m*8
    addq %r12, %rax       # + j (since j is already in bytes * 8)
    # Wait, need to multiply j by 8 too. Let me fix:
    # Actually, let me use a different approach with separate counters
    # Use r14 = byte offset for A
    movq %r13, %r14       # i (will compute offset)
    imulq %rdi, %r14      # i*m
    shlq $3, %r14         # i*m*8
    leaq (%r14, %r12, 8), %r14  # i*m*8 + j*8
    movsd (%rdx, %r14), %xmm1   # A[i*m+j]
    movsd (%r10, %r13, 8), %xmm2 # r[i]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r13
    cmpq %rsi, %r13
    jl   .Ls_loop_i
    movsd %xmm0, (%rcx, %r12, 8)
    incq %r12
    cmpq %rdi, %r12
    jl   .Ls_loop_j

    # ---- Compute q (normal multiply): q[i] = sum_{j=0}^{m-1} A[i*m+j] * p[j] ----
    xor  %r13, %r13       # i = 0 (callee-saved)
.Lq_loop_i:
    xorpd %xmm0, %xmm0    # sum = 0.0
    xor  %r12, %r12       # j = 0 (callee-saved)
.Lq_loop_j:
    # Address = A + i*m*8 + j*8
    movq %r13, %r14       # i
    imulq %rdi, %r14      # i*m
    shlq $3, %r14         # i*m*8
    leaq (%r14, %r12, 8), %r14  # i*m*8 + j*8
    movsd (%rdx, %r14), %xmm1   # A[i*m+j]
    movsd (%r9, %r12, 8), %xmm2 # p[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r12
    cmpq %rdi, %r12
    jl   .Lq_loop_j
    movsd %xmm0, (%r8, %r13, 8)
    incq %r13
    cmpq %rsi, %r13
    jl   .Lq_loop_i

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    ret
    .size bicg, .-bicg
