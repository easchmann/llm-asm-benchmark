# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Arguments (System V AMD64):
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y

.globl gesummv
.type gesummv,@function

gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12

    # keep alpha/beta in xmm8/xmm9 (caller-saved, no need to preserve)
    movsd   %xmm0, %xmm8        # alpha
    movsd   %xmm1, %xmm9        # beta

    xorq    %r10, %r10          # i = 0

.Lrow_loop:
    movq    %r10, %rax
    imulq   %rdi, %rax          # i*n
    leaq    (%rsi,%rax,8), %r11 # A + i*n
    leaq    (%rdx,%rax,8), %rbx # B + i*n

    xorpd   %xmm2, %xmm2        # tmp_acc = 0
    xorpd   %xmm3, %xmm3        # y_acc = 0

    xorq    %r12, %r12          # j = 0
.Linner_loop:
    cmpq    %rdi, %r12
    jge     .Linner_end

    movsd   (%r11,%r12,8), %xmm4   # A[i*n+j]
    movsd   (%rbx,%r12,8), %xmm5   # B[i*n+j]
    movsd   (%r8,%r12,8), %xmm6    # x[j]

    mulsd   %xmm6, %xmm4
    addsd   %xmm4, %xmm2            # tmp_acc += A*x

    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm3            # y_acc += B*x

    incq    %r12
    jmp     .Linner_loop

.Linner_end:
    mulsd   %xmm8, %xmm2            # alpha * tmp_acc
    mulsd   %xmm9, %xmm3            # beta * y_acc
    addsd   %xmm3, %xmm2            # result
    movsd   %xmm2, (%r9,%r10,8)     # store y[i]

    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow_loop

    popq    %r12
    popq    %rbx

.Ldone:
    ret
