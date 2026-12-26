    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          # r15 = n
    movq    %rsi, %r12          # r12 = L
    movq    %rdx, %r13          # r13 = x
    movq    %rcx, %r14          # r14 = y

    testq   %r15, %r15
    jle     .Ldone              # n <= 0

    xorl    %ebx, %ebx          # i = 0

.Louter:
    # Zero accumulator for row i
    xorpd   %xmm0, %xmm0

    # Compute row offset: i * n
    movq    %r15, %rax
    imulq   %rbx, %rax
    leaq    (%r12,%rax,8), %r8  # r8 = &L[i*n]

    xorl    %ecx, %ecx          # j = 0

.Linner:
    # Load L[i*n + j], x[j], multiply and add
    movsd   (%r8,%rcx,8), %xmm1
    movsd   (%r13,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %rbx, %rcx
    jle     .Linner

    # Store result
    movsd   %xmm0, (%r14,%rbx,8)

    incq    %rbx
    cmpq    %r15, %rbx
    jl      .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   trmv, .-trmv
