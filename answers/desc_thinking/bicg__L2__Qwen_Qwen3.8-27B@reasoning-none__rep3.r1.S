    .globl bicg
    .type bicg, @function
bicg:
    # Arguments (System V):
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    # 5 pushes = 40 bytes
    # Original [rsp+8] = r. After 5 pushes, new rsp = old rsp - 40.
    # Old rsp+8 = new rsp + 40 + 8 = new rsp + 48.
    # So r is at [rsp+48].

    movq 48(%rsp), %rbp    # r pointer

    movq %rdi, %r12     # m
    movq %rsi, %r13     # n
    movq %rdx, %r14     # A
    movq %rcx, %r15     # s
    movq %r8, %rbx      # q
    movq %r9, %r10      # p (using r10, which is caller-saved but we don't save it since it's not callee-saved)
    # Wait, r10 is not callee-saved, so we don't need to save it, but we should be careful not to clobber it if the caller expects it.
    # Actually, the System V ABI says r10 is caller-saved, so we can use it freely without saving.

    # Zero out s[0..m-1]
    # Use scalar loop for simplicity and correctness
    xorq %rcx, %rcx     # index
.Lzero_s:
    cmpq %r12, %rcx
    jge .Lzero_done
    movsd $0, 8(%r15, %rcx, 8)
    incq %rcx
    jmp .Lzero_s
.Lzero_done:

    # Main loop: for i = 0 to n-1
    xorq %rcx, %rcx     # i = 0
.Louter:
    cmpq %r13, %rcx
    jge .Lend_outer

    # Compute &A[i][0] = A + i * m * 8
    movq %rcx, %rax
    imulq %r12, %rax    # rax = i * m
    shlq $3, %rax       # rax = i * m * 8
    addq %r14, %rax     # rax = &A[i][0]

    # Load r[i]
    leaq 8(%r10, %rcx, 8), %rdx
    movsd (%rdx), %xmm0  # xmm0 = r[i]

    # Initialize accumulator for q[i]
    xorpd %xmm1, %xmm1

    # Inner loop: for j = 0 to m-1
    xorq %rdx, %rdx     # j = 0
.Linner:
    cmpq %r12, %rdx
    jge .Linner_done

    # A[i][j] is at rax + 8*j
    leaq 8(%rax, %rdx, 8), %rsi
    movsd (%rsi), %xmm2  # xmm2 = A[i][j]

    # Load p[j]
    leaq 8(%r10, %rdx, 8), %rsi
    movsd (%rsi), %xmm3  # xmm3 = p[j]

    # q[i] += A[i][j] * p[j]
    mulsd %xmm3, %xmm2   # xmm2 = A[i][j] * p[j]
    addsd %xmm2, %xmm1   # xmm1 += A[i][j] * p[j]

    # s[j] += A[i][j] * r[i]
    # First compute A[i][j] * r[i]
    movsd %xmm2, %xmm4   # save A[i][j]
    mulsd %xmm0, %xmm4   # xmm4 = A[i][j] * r[i]

    # Load s[j], add, store
    leaq 8(%r15, %rdx, 8), %rsi
    movsd (%rsi), %xmm3  # xmm3 = s[j]
    addsd %xmm4, %xmm3   # xmm3 = s[j] + A[i][j] * r[i]
    movsd %xmm3, (%rsi)  # store back

    incq %rdx
    jmp .Linner

.Linner_done:
    # Store q[i]
    leaq 8(%rbx, %rcx, 8), %rdi
    movsd %xmm1, (%rdi)

    incq %rcx
    jmp .Louter

.Lend_outer:
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size bicg, .-bicg
