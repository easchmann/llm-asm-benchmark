    .text
    .globl  atax
    .type   atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# Arguments:
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    # Row stride in bytes.
    movq    %rsi, %r10
    salq    $3, %r10

    # y[j] = 0.0 for all j.
    xorpd   %xmm0, %xmm0
    xorl    %eax, %eax
.Lzero_y:
    movsd   %xmm0, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lzero_y

.Lrow_loop:
    # Compute tmp[i] = dot(A[i,*], x).
    xorpd   %xmm0, %xmm0
    xorl    %eax, %eax
.Ldot_loop:
    movsd   (%rdx,%rax,8), %xmm1
    mulsd   (%rcx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Ldot_loop

    movsd   %xmm0, (%r9)
    addq    $8, %r9

    # y[j] += A[i,j] * tmp[i].
    xorl    %eax, %eax
.Lupdate_loop:
    movsd   (%rdx,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r8,%rax,8), %xmm1
    movsd   %xmm1, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lupdate_loop

    # Advance to the next row of A.
    addq    %r10, %rdx
    decq    %rdi
    jnz     .Lrow_loop

    ret

    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
