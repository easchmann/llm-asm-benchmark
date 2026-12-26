.file "gemm.s"
.text
.globl gemm
.type gemm, @function

gemm:
    # Prologue - save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp          # alignment + space for alpha/beta

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    # Save parameters in callee-saved registers
    movq %rdi, %r15        # ni
    movq %rsi, %r14        # nj
    movq %rdx, %r13        # nk
    movq %rcx, %r12        # C
    movq %r8, %rbx         # A
    movq %r9, %r11         # B (need another reg since r11 is caller-saved)

    # Save alpha and beta on stack
    movsd %xmm0, -16(%rbp)  # alpha
    movsd %xmm1, -24(%rbp)  # beta

    # Main loops - use caller-saved registers for loop counters
    xorl %eax, %eax        # i = 0

.Li_loop:
    cmpq %r15, %rax
    jge .Lend

    # Compute row start of C: i * nj * 8
    movq %rax, %r8
    imulq %r14, %r8        # i * nj
    leaq (%r12,%r8,8), %r10   # base address of row i in C

    xorl %r9d, %r9d        # j = 0

.Lj_loop:
    cmpq %r14, %r9
    jge .Lnext_i

    # Compute C[i][j] and multiply by beta
    movsd (%r10,%r9,8), %xmm0   # load C[i][j]
    mulsd -24(%rbp), %xmm0      # C * beta
    movsd %xmm0, -8(%rbp)       # accumulator

    # Dot product loop over k
    xorl %edi, %edi        # k = 0

.Lk_loop:
    cmpq %r13, %rdi
    jge .Lstore

    # Compute A[i][k] address: A + (i*nk + k)*8
    movq %rbx, %rdx
    movq %rax, %rcx
    imulq %r13, %rcx       # i * nk
    addq %rdi, %rcx
    movsd (%rdx,%rcx,8), %xmm0   # load A[i][k]

    # Compute B[k][j] address: B + (k*nj + j)*8
    movq %r11, %rdx
    movq %rdi, %rcx
    imulq %r14, %rcx       # k * nj
    addq %r9, %rcx
    movsd (%rdx,%rcx,8), %xmm1   # load B[k][j]

    # acc += alpha * A[i][k] * B[k][j]
    mulsd -16(%rbp), %xmm0       # alpha * A
    mulsd %xmm1, %xmm0           # * B
    addsd -8(%rbp), %xmm0        # + acc
    movsd %xmm0, -8(%rbp)        # store acc

    incq %rdi
    jmp .Lk_loop

.Lstore:
    movsd -8(%rbp), %xmm0
    movsd %xmm0, (%r10,%r9,8)    # store result to C[i][j]
    incq %r9
    jmp .Lj_loop

.Lnext_i:
    incq %rax
    jmp .Li_loop

.Lend:
    # Epilogue - restore callee-saved registers
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
.section .note.GNU-stack,"",@progbits
