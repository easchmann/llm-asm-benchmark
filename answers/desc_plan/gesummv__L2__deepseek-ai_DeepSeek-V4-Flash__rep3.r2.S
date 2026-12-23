.globl gesummv
.text

gesummv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack to 16 after 5 pushes (40 bytes)

    movq %rdi, %rbx        # n
    movq %rcx, %r15        # save tmp pointer in r15

    # Save alpha and beta in callee-saved XMM registers? No, XMM are caller-saved.
    # We'll use stack to save them.
    movsd %xmm0, (%rsp)    # save alpha at stack
    movsd %xmm1, 8(%rsp)   # save beta at stack

    vzeroupper

    xorq %rax, %rax        # i = 0

outer_loop:
    cmpq %rbx, %rax
    jge outer_done

    # rowA = A + i*n*8, rowB = B + i*n*8
    movq %rax, %r10
    imulq %rbx, %r10       # i*n
    leaq (%rsi,%r10,8), %r12   # r12 = rowA
    leaq (%rdx,%r10,8), %r13   # r13 = rowB

    # zero accumulators
    vxorpd %ymm2, %ymm2, %ymm2   # A part
    vxorpd %ymm4, %ymm4, %ymm4   # B part

    xorq %rcx, %rcx        # j = 0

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
    movsd (%r10), %xmm5       # A[i,j]

    # Load B[i,j]
    movq %r13, %r10
    leaq (%r10,%rcx,8), %r10
    movsd (%r10), %xmm6       # B[i,j]

    # Load x[j]
    movq %r8, %r10
    leaq (%r10,%rcx,8), %r10
    movsd (%r10), %xmm7       # x[j]

    # sumA += A[i,j] * x[j]  (accumulate in xmm5)
    mulsd %xmm7, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2

    # sumB += B[i,j] * x[j]
    mulsd %xmm7, %xmm6
    vaddsd %xmm6, %xmm4, %xmm4

    incq %rcx
    jmp scalar_remainder

reduction:
    # horizontal reduce ymm2 -> xmm5 (sumA)
    vextractf128 $1, %ymm2, %xmm0
    vaddpd %xmm0, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm0
    vaddsd %xmm0, %xmm2, %xmm5

    # horizontal reduce ymm4 -> xmm6 (sumB)
    vextractf128 $1, %ymm4, %xmm0
    vaddpd %xmm0, %xmm4, %xmm4
    vpermilpd $1, %xmm4, %xmm0
    vaddsd %xmm0, %xmm4, %xmm6

    # tmp[i] = sumA
    movq %r15, %r10
    movq %rax, %r11
    imulq $8, %r11
    movsd %xmm5, (%r10,%r11)

    # y[i] = alpha * sumA + beta * sumB
    # reload alpha and beta from stack
    movsd (%rsp), %xmm0      # alpha
    movsd 8(%rsp), %xmm1     # beta

    mulsd %xmm5, %xmm0       # alpha * sumA
    mulsd %xmm6, %xmm1       # beta * sumB
    addsd %xmm1, %xmm0       # alpha*sumA + beta*sumB

    movq %r9, %r10
    movq %rax, %r11
    imulq $8, %r11
    movsd %xmm0, (%r10,%r11)

    incq %rax
    jmp outer_loop

outer_done:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size gesummv, .-gesummv
