# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Uses only caller-saved registers, plus r12 (saved/restored).

    .text
    .globl atax
    .type atax, @function

atax:
    pushq %r12

    # y[0..n-1] = 0
    xorl  %eax, %eax
    xorpd %xmm0, %xmm0
.Lzero:
    cmpq  %rsi, %rax
    jge   .Lzero_done
    movsd %xmm0, (%r8,%rax,8)
    incq  %rax
    jmp   .Lzero
.Lzero_done:

    xorl  %r10d, %r10d              # i = 0
.Lrow:
    cmpq  %rdi, %r10
    jge   .Lexit

    # r11 = &A[i*n]
    movq  %r10, %r11
    imulq %rsi, %r11
    leaq  (%rdx,%r11,8), %r11

    # t = sum_j A[i][j] * x[j]
    xorpd %xmm1, %xmm1
    xorl  %eax, %eax
.Ldot:
    cmpq  %rsi, %rax
    jge   .Ldot_done
    movsd (%r11,%rax,8), %xmm2
    mulsd (%rcx,%rax,8), %xmm2
    addsd %xmm2, %xmm1
    incq  %rax
    jmp   .Ldot
.Ldot_done:

    # tmp[i] = t
    movsd %xmm1, (%r9,%r10,8)

    # xmm1 = [t, t]
    unpcklpd %xmm1, %xmm1

    # y[j] += A[i][j] * t, two elements at a time
    xorl  %eax, %eax
.Laxpy2:
    leaq  2(%rax), %r12
    cmpq  %rsi, %r12
    jg    .Laxpy1                   # fewer than 2 elements left
    movupd (%r11,%rax,8), %xmm2
    mulpd %xmm1, %xmm2
    movupd (%r8,%rax,8), %xmm3
    addpd %xmm2, %xmm3
    movupd %xmm3, (%r8,%rax,8)
    addq  $2, %rax
    jmp   .Laxpy2

.Laxpy1:
    cmpq  %rsi, %rax
    jge   .Lrow_next
    movsd (%r11,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd (%r8,%rax,8), %xmm2
    movsd %xmm2, (%r8,%rax,8)
    incq  %rax
    jmp   .Laxpy1

.Lrow_next:
    incq  %r10
    jmp   .Lrow

.Lexit:
    popq  %r12
    ret

    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
