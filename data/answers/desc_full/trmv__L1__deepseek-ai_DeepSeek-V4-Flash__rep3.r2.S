    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp          # n
    movq %rsi, %rbx          # L
    movq %rdx, %r12          # x
    movq %rcx, %r13          # y

    xorq %r14, %r14          # i = 0
.Lrow_loop:
    cmpq %rbp, %r14
    jge .Ldone

    vxorpd %xmm0, %xmm0, %xmm0    # sum = 0

    # row_base = L + i*n
    movq %rbp, %rax
    imulq %r14, %rax
    leaq (%rbx,%rax,8), %r10      # r10 = &L[i][0]
    movq %r12, %r11               # r11 = x

    xorq %r15, %r15               # j = 0
.Linner_loop:
    cmpq %r14, %r15
    jg .Linner_done

    movsd (%r10,%r15,8), %xmm1    # L[i][j]
    mulsd (%r11,%r15,8), %xmm1    # * x[j]
    addsd %xmm1, %xmm0

    incq %r15
    jmp .Linner_loop

.Linner_done:
    movsd %xmm0, (%r13,%r14,8)    # y[i] = sum
    incq %r14
    jmp .Lrow_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size trmv, .-trmv
