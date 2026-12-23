    .text
    .globl  trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# y = L * x, where L is n x n lower triangular (row-major), only j <= i used.
# Uses SSE2 scalar double-precision instructions.

trmv:
    pushq   %rbp
    pushq   %rbx

    movq    %rdi, %rbp      # n
    movq    %rsi, %r8       # L pointer
    movq    %rdx, %r9       # x pointer
    movq    %rcx, %r10      # y pointer

    xorl    %ebx, %ebx      # i = 0

.Louter:
    cmpq    %rbp, %rbx      # if i >= n, done
    jge     .Ldone

    # row_ptr = L + i * n * 8
    movq    %rbx, %rax
    imulq   %rbp, %rax      # rax = i * n
    shlq    $3, %rax        # multiply by 8
    addq    %r8, %rax       # row_ptr

    xorpd   %xmm0, %xmm0    # sum = 0.0
    xorl    %ecx, %ecx      # j = 0

.Linner:
    cmpq    %rbx, %rcx      # if j > i, exit inner loop
    jg      .Lend_inner

    movsd   (%r9,%rcx,8), %xmm1    # x[j]
    movsd   (%rax,%rcx,8), %xmm2   # L[i][j]
    mulsd   %xmm1, %xmm2           # L[i][j] * x[j]
    addsd   %xmm2, %xmm0           # sum += ...

    incq    %rcx
    jmp     .Linner

.Lend_inner:
    movsd   %xmm0, (%r10,%rbx,8)   # y[i] = sum
    incq    %rbx
    jmp     .Louter

.Ldone:
    popq    %rbx
    popq    %rbp
    ret

    .size   trmv, .-trmv
