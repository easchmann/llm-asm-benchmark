# x86-64 assembly implementation of mm2
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V calling convention:
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# xmm0 = alpha
# xmm1 = beta
# r8  = tmp
# r9  = A
# [stack+0] = B
# [stack+8] = C
# [stack+16] = D

.text
.globl mm2
.type mm2, @function

mm2:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rsp, %rbp
    subq $16, %rsp

    # Load parameters
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # B, C, D from stack (at 8(%rbp), 16(%rbp), 24(%rbp))

    # Save sizes
    movq %rdi, %r12      # ni
    movq %rsi, %r13      # nj
    movq %rdx, %r14      # nk
    movq %rcx, %r15      # nl

    # Save alpha and beta
    movapd %xmm0, %xmm5  # alpha
    movapd %xmm1, %xmm4  # beta

    # Save pointers
    movq %r8, %r10       # tmp
    movq %r9, %r11       # A
    movq 8(%rbp), %rbx   # B
    movq 16(%rbp), %r9   # C
    movq 24(%rbp), %r8   # D

    # Part 1: Compute tmp = alpha * (A * B)
    # For each i in 0..ni-1, j in 0..nj-1:
    #   tmp[i][j] = alpha * sum_{k=0}^{nk-1} A[i][k] * B[k][j]

    # i = 0
    xorq %r14, %r14      # i (using r14 temporarily as i counter, but we need nk... let me use different)
    # Actually, let me use explicit registers:
    # i in %rax, j in %rdx, k in %rcx

    xorl %eax, %eax      # i = 0
    .L_i_loop_start:
    # i loop: for i = 0 to ni-1
    movq %r12, %rcx
    cmpq %rax, %rcx
    jge .L_i_loop_end

    # j loop: for j = 0 to nj-1
    xorl %edx, %edx
    .L_j_loop_start:
    movq %r13, %rcx
    cmpq %rdx, %rcx
    jge .L_j_loop_end

    # k loop: compute dot product of A[i] and B[:,j]
    xorl %ecx, %ecx
    xorpd %xmm0, %xmm0   # accumulator = 0

    .L_k_loop_start:
    movq %r14, %rcx      # wait, r14 is nk. We're overwriting ecx which is k. Let me be more careful.
    # Actually, I need to use a register for k that doesn't conflict. Let me use %rdi for k.
    # But rdi is ni. Let me reload ni when needed or use a different approach.

    # Let me restart with cleaner register usage:
    # i in %r12 (but that's ni). Let me use:
    # i in %rax, j in %rdx, k in %rcx
    # ni in %r12, nj in %r13, nk in %r14, nl in %r15
    # tmp in %r10, A in %r11, B in %rbx, C in %r9, D in %r8
    # alpha in %xmm5, beta in %xmm4

    # Reload the loop structure properly:

    # i = 0
    movq $0, %rax
    .L_i_start:
    cmpq %r12, %rax      # if i >= ni, exit
    jge .L_i_end

    # j = 0
    movq $0, %rdx
    .L_j_start:
    cmpq %r13, %rdx      # if j >= nj, exit
    jge .L_next_i

    # k = 0
    movq $0, %rcx
    xorpd %xmm0, %xmm0   # acc = 0

    .L_k_start:
    cmpq %r14, %rcx      # if k >= nk, exit
    jge .L_store_tmp

    # A[i][k] is at A + i*nk + k
    movq %rax, %rsi      # rsi = i
    imulq %r14, %rsi     # rsi = i * nk
    addq %rcx, %rsi      # rsi = i * nk + k
    movsd (%r11,%rsi,1), %xmm1  # xmm1 = A[i][k]

    # B[k][j] is at B + k*nj + j
    movq %rcx, %rsi      # rsi = k
    imulq %r13, %rsi     # rsi = k * nj
    addq %rdx, %rsi      # rsi = k * nj + j
    movsd (%rbx,%rsi,1), %xmm2  # xmm2 = B[k][j]

    # acc += A[i][k] * B[k][j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    # k++
    incq %rcx
    jmp .L_k_start

    .L_store_tmp:
    # tmp[i][j] = alpha * acc
    # tmp[i][j] is at tmp + i*nj + j
    mulsd %xmm5, %xmm0   # xmm0 = alpha * acc
    movq %rax, %rsi      # rsi = i
    imulq %r13, %rsi     # rsi = i * nj
    addq %rdx, %rsi      # rsi = i * nj + j
    movsd %xmm0, (%r10,%rsi,1)  # store to tmp[i][j]

    # j++
    incq %rdx
    jmp .L_j_start

    .L_next_i:
    # i++
    incq %rax
    jmp .L_i_start

    .L_i_end:
    # Part 2: D = beta * D + tmp * C
    # For each i in 0..ni-1, j in 0..nl-1:
    #   D[i][j] = beta * D[i][j] + sum_{k=0}^{nj-1} tmp[i][k] * C[k][j]

    # i = 0
    movq $0, %rax
    .L_i2_start:
    cmpq %r12, %rax      # if i >= ni, exit
    jge .L_finish

    # j = 0
    movq $0, %rdx
    .L_j2_start:
    cmpq %r15, %rdx      # if j >= nl, exit
    jge .L_next_i2

    # k = 0
    movq $0, %rcx
    xorpd %xmm0, %xmm0   # acc = 0

    .L_k2_start:
    cmpq %r13, %rcx      # if k >= nj, exit
    jge .L_store_D

    # tmp[i][k] is at tmp + i*nj + k
    movq %rax, %rsi      # rsi = i
    imulq %r13, %rsi     # rsi = i * nj
    addq %rcx, %rsi      # rsi = i * nj + k
    movsd (%r10,%rsi,1), %xmm1  # xmm1 = tmp[i][k]

    # C[k][j] is at C + k*nl + j
    movq %rcx, %rsi      # rsi = k
    imulq %r15, %rsi     # rsi = k * nl
    addq %rdx, %rsi      # rsi = k * nl + j
    movsd (%r9,%rsi,1), %xmm2  # xmm2 = C[k][j]

    # acc += tmp[i][k] * C[k][j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    # k++
    incq %rcx
    jmp .L_k2_start

    .L_store_D:
    # D[i][j] = beta * D[i][j] + acc
    # First load D[i][j]
    movq %rax, %rsi      # rsi = i
    imulq %r15, %rsi     # rsi = i * nl
    addq %rdx, %rsi      # rsi = i * nl + j
    movsd (%r8,%rsi,1), %xmm3  # xmm3 = D[i][j]

    # D[i][j] = beta * D[i][j] + acc
    mulsd %xmm4, %xmm3   # xmm3 = beta * D[i][j]
    addsd %xmm0, %xmm3   # xmm3 = beta * D[i][j] + acc

    # Store back
    movsd %xmm3, (%r8,%rsi,1)

    # j++
    incq %rdx
    jmp .L_j2_start

    .L_next_i2:
    # i++
    incq %rax
    jmp .L_i2_start

    .L_finish:
    # Restore and return
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
