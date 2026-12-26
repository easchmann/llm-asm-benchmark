    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    # Save callee-saved registers we use
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp           # Align stack to 16 bytes (8 bytes pushed + 8 = 16)

    movq %rdi, %r13         # n
    movq %rsi, %r14         # L
    movq %rdx, %r15         # x
    movq %rcx, %rbx         # y

    # Loop over i from 0 to n-1
    xorq %r12, %r12         # i = 0
.Li_loop:
    cmpq %r13, %r12
    jge .Ldone

    # y[i] = 0.0
    xorps %xmm0, %xmm0
    movsd %xmm0, (%rbx, %r12, 8)

    # inner loop j = 0..i
    xorq %rbp, %rbp         # j = 0
.Lj_loop:
    cmpq %r12, %rbp
    jg .Lnext_i

    # compute index = i*n + j
    movq %r12, %rax
    imulq %r13, %rax
    addq %rbp, %rax

    # load L[i*n + j] and x[j], multiply accumulate
    movsd (%r14, %rax, 8), %xmm1
    movsd (%r15, %rbp, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    # update y[i]
    movsd %xmm0, (%rbx, %r12, 8)

    incq %rbp
    jmp .Lj_loop

.Lnext_i:
    incq %r12
    jmp .Li_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size trmv, .-trmv
