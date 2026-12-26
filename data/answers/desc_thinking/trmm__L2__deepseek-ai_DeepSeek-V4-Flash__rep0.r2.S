    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r8          # m
    movq %rsi, %r9          # n
    movq %r9, %r10          # leading dimension of B = n
    movq %r8, %r11          # leading dimension of A = m

    xorq %r12, %r12         # i = 0
.Lrow_loop:
    cmpq %r8, %r12
    jge .Ldone

    # rbx = &B[i][0]
    movq %r12, %rax
    imulq %r10, %rax
    leaq (%rcx,%rax,8), %rbx

    # Scale B[i][*] by alpha
    xorq %r13, %r13
.Lacc_init:
    cmpq %r9, %r13
    jge .Lk_loop_setup
    movsd (%rbx,%r13,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rbx,%r13,8)
    incq %r13
    jmp .Lacc_init

.Lk_loop_setup:
    leaq 1(%r12), %r14         # k = i+1
.Lk_loop:
    cmpq %r8, %r14
    jge .Lnext_row

    # a = alpha * A[k][i]
    movq %r14, %rax
    imulq %r11, %rax
    addq %r12, %rax
    leaq (%rdx,%rax,8), %r15
    movsd (%r15), %xmm2
    mulsd %xmm0, %xmm2

    # rax = &B[k][0]
    movq %r14, %rax
    imulq %r10, %rax
    leaq (%rcx,%rax,8), %rax

    xorq %r13, %r13
.Lj_loop:
    cmpq %r9, %r13
    jge .Lk_done
    movsd (%rbx,%r13,8), %xmm3
    movsd (%rax,%r13,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rbx,%r13,8)
    incq %r13
    jmp .Lj_loop

.Lk_done:
    incq %r14
    jmp .Lk_loop

.Lnext_row:
    incq %r12
    jmp .Lrow_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size trmm, .-trmm
