# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Args (SysV x86-64):
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y

.text
.globl gesummv
.type gesummv,@function

gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %r12
    pushq   %r13
    pushq   %r14

    # We'll keep alpha in xmm8, beta in xmm9 across the outer loop.
    movsd   %xmm0, %xmm8
    movsd   %xmm1, %xmm9

    xorq    %r10, %r10          # i = 0

.Louter:
    xorpd   %xmm2, %xmm2        # tmp_acc = 0.0
    xorpd   %xmm3, %xmm3        # y_acc = 0.0

    movq    %r10, %rax
    imulq   %rdi, %rax          # i*n
    leaq    (%rsi,%rax,8), %r11 # A + i*n  -> row pointer for A
    leaq    (%rdx,%rax,8), %r12 # B + i*n  -> row pointer for B
    movq    %r8, %r13           # x pointer, reset each row
    movq    %rdi, %r14          # j counter = n

.Linner:
    movsd   (%r11), %xmm4       # A[i*n+j]
    movsd   (%r13), %xmm6       # x[j]
    mulsd   %xmm6, %xmm4
    addsd   %xmm4, %xmm2

    movsd   (%r12), %xmm5       # B[i*n+j]
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm3

    addq    $8, %r11
    addq    $8, %r12
    addq    $8, %r13
    decq    %r14
    jnz     .Linner

    # tmp[i] = tmp_acc  (scratch, store anyway)
    movq    %r10, %rax
    movsd   %xmm2, (%rcx,%rax,8)

    # y[i] = alpha*tmp_acc + beta*y_acc
    movsd   %xmm8, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm9, %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm7
    movsd   %xmm7, (%r9,%rax,8)

    incq    %r10
    cmpq    %rdi, %r10
    jl      .Louter

    popq    %r14
    popq    %r13
    popq    %r12

.Ldone:
    ret

.size gesummv, .-gesummv
