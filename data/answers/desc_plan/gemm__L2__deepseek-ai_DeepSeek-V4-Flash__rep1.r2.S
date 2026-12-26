    .globl gemm
    .text
gemm:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %rbx          # rbx = ni
    movq %rsi, %rbp          # rbp = nj
    movq %rdx, %r12          # r12 = nk
    movsd %xmm0, %xmm10      # xmm10 = alpha (double)
    movsd %xmm1, %xmm11      # xmm11 = beta (double)
    movq %rcx, %r13          # r13 = C base
    movq %r8, %r14           # r14 = A base
    movq %r9, %r15           # r15 = B base

    # Broadcast alpha and beta to YMM registers once
    vbroadcastsd %xmm10, %ymm10   # ymm10 = alpha broadcast
    vbroadcastsd %xmm11, %ymm11   # ymm11 = beta broadcast

    # Outer loop over i
    xorl %eax, %eax              # i = 0
.Lloop_i:
    cmpq %rbx, %rax
    jge .Lend_i

    # Compute row pointers
    movq %rax, %rdx
    imulq %r12, %rdx             # rdx = i * nk
    imulq %rbp, %rax, %rcx       # rcx = i * nj
    leaq (%r14,%rdx,8), %rsi     # rsi = A_row = A + i*nk*8
    leaq (%r13,%rcx,8), %rdi     # rdi = C_row = C + i*nj*8

    # Vectorized j loop (blocks of 4)
    xorl %r8d, %r8d              # j = 0
.Lloop_j_vec:
    leaq 4(%r8), %r9
    cmpq %rbp, %r9
    jg .Lloop_j_scalar

    # Zero accumulator
    vxorpd %ymm0, %ymm0, %ymm0

    # k loop
    xorl %ecx, %ecx              # k = 0
.Lloop_k_vec:
    cmpq %r12, %rcx
    jge .Lend_k_vec

    # Load a = A_row[k] and broadcast
    movsd (%rsi,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Load B[k*nj + j .. j+3]
    movq %rcx, %r10
    imulq %rbp, %r10             # r10 = k * nj
    addq %r8, %r10               # r10 = k*nj + j
    vmovupd (%r15,%r10,8), %ymm2

    # accumulate: ymm0 += a * B
    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq %rcx
    jmp .Lloop_k_vec
.Lend_k_vec:

    # alpha * sum
    vmulpd %ymm10, %ymm0, %ymm0

    # beta * C_row[j..j+3]
    vmovupd (%rdi,%r8,8), %ymm2
    vmulpd %ymm11, %ymm2, %ymm2
    vaddpd %ymm0, %ymm2, %ymm2

    # store back
    vmovupd %ymm2, (%rdi,%r8,8)

    addq $4, %r8
    jmp .Lloop_j_vec

.Lloop_j_scalar:
    cmpq %rbp, %r8
    jge .Lend_j

    # scalar dot product for one j
    xorpd %xmm0, %xmm0           # sum = 0.0
    xorl %ecx, %ecx              # k = 0
.Lloop_k_scalar:
    cmpq %r12, %rcx
    jge .Lend_k_scalar

    movsd (%rsi,%rcx,8), %xmm1          # a
    movq %rcx, %r10
    imulq %rbp, %r10
    addq %r8, %r10
    movsd (%r15,%r10,8), %xmm2          # b
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rcx
    jmp .Lloop_k_scalar
.Lend_k_scalar:

    # C_val = alpha*sum + beta*C
    movsd (%rdi,%r8,8), %xmm1          # C
    mulsd %xmm11, %xmm1                # beta*C
    mulsd %xmm10, %xmm0                # alpha*sum
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%r8,8)

    incq %r8
    jmp .Lloop_j_scalar
.Lend_j:

    incq %rax
    jmp .Lloop_i
.Lend_i:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
