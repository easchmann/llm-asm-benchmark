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
    subq $8, %rsp          # alignment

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

    # Main loops
    xorl %r9d, %r9d        # i = 0

.Li_loop:
    cmpq %r15, %r9
    jge .Lend

    movq %r9, %rdi
    imulq %r14, %rdi       # i * nj
    leaq (%r12,%rdi,8), %r10   # base address of row i in C

    xorl %r8d, %r8d        # j = 0

.Lj_loop:
    cmpq %r14, %r8
    jge .Lnext_i

    # Compute C[i*nj + j] and multiply by beta
    movsd (%r10,%r8,8), %xmm0   # load C[i][j]
    mulsd -24(%rbp), %xmm0      # C * beta
    movsd %xmm0, -8(%rbp)       # accumulator

    # Dot product loop over k
    xorl %eax, %eax        # k = 0

.Lk_loop:
    cmpq %r13, %rax
    jge .Lstore

    # Compute addresses
    # A[i][k] = A + i*nk + k
    movq %rbx, %rdx
    movq %r9, %rdi
    imulq %r13, %rdi       # i * nk
    addq %rax, %rdi
    movsd (%rdx,%rdi,8), %xmm0   # load A[i][k]

    # B[k][j] = B + k*nj + j
    movq %r11, %rdx
    movq %rax, %rdi
    imulq %r14, %rdi       # k * nj
    addq %r8, %rdi
    movsd (%rdx,%rdi,8), %xmm1   # load B[k][j]

    # acc += alpha * A[i][k] * B[k][j]
    mulsd -16(%rbp), %xmm0       # alpha * A
    mulsd %xmm1, %xmm0           # * B
    addsd -8(%rbp), %xmm0        # + acc
    movsd %xmm0, -8(%rbp)        # store acc

    incq %rax
    jmp .Lk_loop

.Lstore:
    movsd -8(%rbp), %xmm0
    movsd %xmm0, (%r10,%r8,8)    # store result to C[i][j]
    incq %r8
    jmp .Lj_loop

.Lnext_i:
    incq %r9
    jmp .Li_loop

.Lend:
    # Epilogue
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
.section .note.GNU-stack,"",@progbits
