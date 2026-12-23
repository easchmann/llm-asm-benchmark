# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# SysV AMD64 argument registers:
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# Scratch usage (all caller-saved, so nothing needs to be preserved):
#   r10 = i, r11 = row stride in bytes (n*8), rax = j
#   rsi/rdx are advanced row by row to point at A[i*n] and B[i*n]
#   xmm2 = tmp accumulator, xmm3 = y accumulator

        .text
        .globl  gesummv
        .type   gesummv, @function

gesummv:
        testq   %rdi, %rdi
        jle     4f                      # n <= 0: nothing to do

        movq    %rdi, %r11
        shlq    $3, %r11                # r11 = n * sizeof(double)
        xorq    %r10, %r10              # i = 0

1:                                      # outer loop over rows
        pxor    %xmm2, %xmm2            # tmp_acc = 0.0
        pxor    %xmm3, %xmm3            # y_acc   = 0.0
        xorq    %rax, %rax              # j = 0

2:                                      # inner loop over columns
        movsd   (%r8,%rax,8), %xmm4     # xmm4 = x[j]
        movapd  %xmm4, %xmm5            # xmm5 = x[j]
        mulsd   (%rsi,%rax,8), %xmm5    # xmm5 = x[j] * A[i*n+j]
        addsd   %xmm5, %xmm2            # tmp_acc += A*x
        mulsd   (%rdx,%rax,8), %xmm4    # xmm4 = x[j] * B[i*n+j]
        addsd   %xmm4, %xmm3            # y_acc   += B*x
        incq    %rax
        cmpq    %rdi, %rax
        jne     2b

        movsd   %xmm2, (%rcx,%r10,8)    # tmp[i] = tmp_acc
        mulsd   %xmm0, %xmm2            # xmm2 = alpha * tmp[i]
        mulsd   %xmm1, %xmm3            # xmm3 = beta  * y_acc
        addsd   %xmm3, %xmm2            # xmm2 = alpha*tmp[i] + beta*y_acc
        movsd   %xmm2, (%r9,%r10,8)     # y[i] = result

        addq    %r11, %rsi              # A row pointer -> row i+1
        addq    %r11, %rdx              # B row pointer -> row i+1
        incq    %r10
        cmpq    %rdi, %r10
        jne     1b

4:
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
