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

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load r pointer into r10
    movq 8(%rsp), %r10   # after 5 pushes, r is at offset 8 from current rsp

    # ---- Compute s: s[j] = sum_{i=0}^{n-1} A[i*m+j] * r[i] ----
    xor  %r12, %r12       # j = 0
.Ls_loop_j:
    xorpd %xmm0, %xmm0
    xor  %r13, %r13       # i = 0
.Ls_loop_i:
    movq %r13, %rax
    imulq %rdi, %rax      # i*m
    shlq $3, %rax         # i*m*8
    leaq (%rax, %r12, 8), %r14  # byte offset = i*m*8 + j*8
    movsd (%rdx, %r14), %xmm1
    movsd (%r10, %r13, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r13
    cmpq %rsi, %r13
    jl   .Ls_loop_i
    movsd %xmm0, (%rcx, %r12, 8)
    incq %r12
    cmpq %rdi, %r12
    jl   .Ls_loop_j

    # ---- Compute q: q[i] = sum_{j=0}^{m-1} A[i*m+j] * p[j] ----
    xor  %r13, %r13       # i = 0
.Lq_loop_i:
    xorpd %xmm0, %xmm0
    xor  %r12, %r12       # j = 0
.Lq_loop_j:
    movq %r13, %rax
    imulq %rdi, %rax      # i*m
    shlq $3, %rax         # i*m*8
    leaq (%rax, %r12, 8), %r14
    movsd (%rdx, %r14), %xmm1
    movsd (%r9, %r12, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r12
    cmpq %rdi, %r12
    jl   .Lq_loop_j
    movsd %xmm0, (%r8, %r13, 8)
    incq %r13
    cmpq %rsi, %r13
    jl   .Lq_loop_i

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size bicg, .-bicg
