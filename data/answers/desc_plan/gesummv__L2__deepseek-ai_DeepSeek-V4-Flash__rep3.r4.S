.globl gesummv
.text

gesummv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $24, %rsp

    movq %rdi, %rbx         # n
    movq %rcx, 0(%rsp)      # save tmp pointer
    movsd %xmm0, 8(%rsp)    # save alpha
    movsd %xmm1, 16(%rsp)   # save beta

    vzeroupper

    xorq %rax, %rax         # i = 0

outer_loop:
    cmpq %rbx, %rax
    jge outer_done

    # rowA = A + i*n*8, rowB = B + i*n*8
    movq %rax, %r10
    imulq %rbx, %r10
    leaq (%rsi,%r10,8), %r12    # r12 = rowA
    leaq (%rdx,%r10,8), %r13    # r13 = rowB

    # zero vector accumulators
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm4, %ymm4, %ymm4

    # zero scalar accumulators (for remainder)
    vxorpd %xmm5, %xmm5, %xmm5
    vxorpd %xmm6, %xmm6, %xmm6

    xorq %rcx, %rcx         # j = 0

vector_loop:
    leaq 8(%rcx), %r10
    cmpq %rbx, %r10
    jg scalar_remainder

    # load x[j..j+7]
    leaq (%r8,%rcx,8), %r14
    vmovupd (%r14), %ymm1

    # A part: ymm2 += A_row[j..j+7] * x[j..j+7]
    leaq (%r12,%rcx,8), %r10
    vmovupd (%r10), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2

    # B part: ymm4 += B_row[j..j+7] * x[j..j+7]
    leaq (%r13,%rcx,8), %r10
    vmovupd (%r10), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vaddpd %ymm3, %ymm4, %ymm4

    addq $8, %rcx
    jmp vector_loop

scalar_remainder:
    cmpq %rbx, %rcx
    jge reduction

    # scalar: sumA += A[i,j]*x[j]; sumB += B[i,j]*x[j]
    # Load A[i,j]
    movq %r12, %r10
    leaq (%r10,%rcx,8), %r10
    movsd (%r10), %xmm0       # A[i,j]

    # Load x[j]
    movq %r8, %r10
    leaq (%r10,%rcx,8), %r10
    movsd (%r10), %xmm1       # x[j]

    mulsd %xmm1, %xmm0        # A[i,j] * x[j]
    vaddsd %xmm0, %xmm5, %xmm5

    # Load B[i,j]
    movq %r13, %r10
    leaq (%r10,%rcx,8), %r10
    movsd (%r10), %xmm0       # B[i,j]

    mulsd %xmm1, %xmm0        # B[i,j] * x[j]
    vaddsd %xmm0, %xmm6, %xmm6

    incq %rcx
    jmp scalar_remainder

reduction:
    # horizontal reduce ymm2 -> xmm0 (sumA_vec)
    vextractf128 $1, %ymm2, %xmm0
    vaddpd %xmm0, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm0
    vaddsd %xmm0, %xmm2, %xmm0    # xmm0 = sumA_vec

    # horizontal reduce ymm4 -> xmm1 (sumB_vec)
    vextractf128 $1, %ymm4, %xmm1
    vaddpd %xmm1, %xmm4, %xmm4
    vpermilpd $1, %xmm4, %xmm1
    vaddsd %xmm1, %xmm4, %xmm1    # xmm1 = sumB_vec

    # combine scalar and vector sums: sumA = xmm0 + xmm5, sumB = xmm1 + xmm6
    vaddsd %xmm5, %xmm0, %xmm0    # sumA
    vaddsd %xmm6, %xmm1, %xmm1    # sumB

    # tmp[i] = sumA
    movq 0(%rsp), %r10
    movq %rax, %r11
    imulq $8, %r11
    movsd %xmm0, (%r10,%r11)

    # y[i] = alpha * sumA + beta * sumB
    movsd 8(%rsp), %xmm2     # alpha
    movsd 16(%rsp), %xmm3    # beta
    mulsd %xmm0, %xmm2       # alpha * sumA
    mulsd %xmm1, %xmm3       # beta * sumB
    addsd %xmm3, %xmm2       # alpha*sumA + beta*sumB

    movq %r9, %r10
    movq %rax, %r11
    imulq $8, %r11
    movsd %xmm2, (%r10,%r11)

    incq %rax
    jmp outer_loop

outer_done:
    vzeroupper
    addq $24, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size gesummv, .-gesummv
