.text
.globl gemm
.type gemm, @function

gemm:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    vbroadcastsd %xmm0, %ymm8    # alpha broadcast
    vbroadcastsd %xmm1, %ymm9    # beta broadcast

    xorl %ebp, %ebp              # i = 0

.Lrow_loop:
    cmpq %rdi, %rbp
    jge .Ldone

    # r14 = A + i*nk*8 (points to start of row i in A)
    movq %r8, %r14               # r14 = A base
    movq %rdx, %rax              # rax = nk
    imulq %rbp, %rax             # rax = i*nk
    leaq (%r14,%rax,8), %r14     # r14 = A + i*nk*8

    # r10 = C + i*nj*8 (points to start of row i in C)
    movq %rcx, %r10              # r10 = C base
    movq %rsi, %rax              # rax = nj
    imulq %rbp, %rax             # rax = i*nj
    leaq (%r10,%rax,8), %r10     # r10 = C + i*nj*8

    xorl %r12d, %r12d            # j0 = 0

.Lj_loop:
    leaq 8(%r12), %rax           # rax = j0 + 8
    cmpq %rsi, %rax              # j0+8 <= nj?
    jg .Lj_tail

    # Vector processing for j-chunk of 8
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0

    # r15 = B + j0*8 (for k=0)
    movq %r9, %r15               # r15 = B base
    leaq (%r15,%r12,8), %r15     # r15 = B + j0*8

    xorl %r13d, %r13d            # k = 0

.Lk_loop_vec:
    cmpq %rdx, %r13              # k < nk?
    jge .Lk_done_vec

    # Load A[i][k] and broadcast
    movq %r13, %rax
    shlq $3, %rax                # k*8
    vbroadcastsd (%r14,%rax), %ymm1

    # Load B[k][j0..j0+7]
    vmovupd (%r15), %ymm2

    # accumulate: ymm0 += ymm1 * ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    # Advance r15 to next B row: += nj*8
    movq %rsi, %rax
    shlq $3, %rax
    addq %rax, %r15

    incq %r13
    jmp .Lk_loop_vec

.Lk_done_vec:
    # scale by alpha
    vmulpd %ymm8, %ymm0, %ymm0

    # Load C, scale by beta, add
    leaq (%r10,%r12,8), %rax
    vmovupd (%rax), %ymm3
    vmulpd %ymm9, %ymm3, %ymm3
    vaddpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%rax)

    addq $8, %r12
    jmp .Lj_loop

.Lj_tail:
    cmpq %rsi, %r12
    jge .Lnext_i

    # scalar processing for tail
.Lj_tail_inner:
    vxorpd %xmm0, %xmm0, %xmm0   # sum = 0

    # r15 = B + j0*8
    movq %r12, %rax
    shlq $3, %rax
    movq %r9, %r15
    addq %rax, %r15

    xorl %r13d, %r13d            # k = 0

.Lk_loop_scalar:
    cmpq %rdx, %r13
    jge .Lk_done_scalar

    # Load A[i][k]
    movq %r13, %rax
    shlq $3, %rax
    movsd (%r14,%rax), %xmm1

    # Load B[k][j0]
    movsd (%r15), %xmm2

    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    # Advance r15: += nj*8
    movq %rsi, %rax
    shlq $3, %rax
    addq %rax, %r15

    incq %r13
    jmp .Lk_loop_scalar

.Lk_done_scalar:
    # scale by alpha
    vmulsd %xmm8, %xmm0, %xmm0

    # Load C, scale by beta, add
    leaq (%r10,%r12,8), %rax
    movsd (%rax), %xmm3
    vmulsd %xmm9, %xmm3, %xmm3
    vaddsd %xmm0, %xmm3, %xmm3
    movsd %xmm3, (%rax)

    incq %r12
    cmpq %rsi, %r12
    jl .Lj_tail_inner

.Lnext_i:
    incq %rbp
    jmp .Lrow_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
