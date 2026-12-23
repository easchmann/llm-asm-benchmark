        .text
        .globl gesummv
        .type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# Integer/pointer args (in order of appearance, skipping float args):
#   n   -> rdi
#   A   -> rsi
#   B   -> rdx
#   tmp -> rcx
#   x   -> r8
#   y   -> r9
# Float args:
#   alpha -> xmm0
#   beta  -> xmm1

gesummv:
        testq   %rdi, %rdi
        jle     .Ldone

        pushq   %r12
        pushq   %r13

        xorq    %r10, %r10            # i = 0

.Louter:
        xorpd   %xmm2, %xmm2          # sum_tmp = 0
        xorpd   %xmm3, %xmm3          # sum_y   = 0
        xorq    %r11, %r11            # j = 0

        movq    %r10, %rax
        imulq   %rdi, %rax            # i*n
        leaq    (%rsi, %rax, 8), %r12 # &A[i*n]
        leaq    (%rdx, %rax, 8), %r13 # &B[i*n]

.Linner:
        movsd   (%r12, %r11, 8), %xmm4
        mulsd   (%r8, %r11, 8), %xmm4
        addsd   %xmm4, %xmm2

        movsd   (%r13, %r11, 8), %xmm5
        mulsd   (%r8, %r11, 8), %xmm5
        addsd   %xmm5, %xmm3

        incq    %r11
        cmpq    %rdi, %r11
        jl      .Linner

        movsd   %xmm2, (%rcx, %r10, 8)   # tmp[i] = sum_tmp

        movapd  %xmm2, %xmm6
        mulsd   %xmm0, %xmm6             # alpha * sum_tmp
        movapd  %xmm3, %xmm7
        mulsd   %xmm1, %xmm7             # beta * sum_y
        addsd   %xmm7, %xmm6
        movsd   %xmm6, (%r9, %r10, 8)    # y[i] = alpha*tmp[i] + beta*sum_y

        incq    %r10
        cmpq    %rdi, %r10
        jl      .Louter

        popq    %r13
        popq    %r12

.Ldone:
        ret

        .size gesummv, .-gesummv
