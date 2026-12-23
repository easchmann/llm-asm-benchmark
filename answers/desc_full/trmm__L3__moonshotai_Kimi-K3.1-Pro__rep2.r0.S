.text
.globl trmm
.type trmm, @function

# void trmm(long m, long n, double alpha,
#           const double *A, double *B)
#
# Arguments:
#   rdi   = m
#   rsi   = n
#   xmm0  = alpha
#   rdx   = A
#   rcx   = B
#
# Rows of B are produced in increasing order.  Thus, when row i is being
# updated, all rows k > i on which it depends still contain their inputs.

trmm:
    pushq   %rbx

    # Replicate alpha into all four lanes of ymm15.
    vmovddup        %xmm0, %xmm15
    vinsertf128     $1, %xmm15, %ymm15, %ymm15

    movq    %rdi, %r10
    shlq    $3, %r10                # r10 = m * sizeof(double)
    movq    %rsi, %r11
    shlq    $3, %r11                # r11 = n * sizeof(double)

    movq    %r11, %rbx
    andq    $-32, %rbx              # bytes covered by full AVX vectors

    movq    %rcx, %r8               # r8  = pointer to B row i
    leaq    (%rdx,%r10), %r9        # r9  = &A[1*m + 0] initially

.Lrow_loop:
    movq    %r9, %rdx               # current A[k*m + i]
    leaq    (%r8,%r11), %rcx        # current B row k, initially k = i+1
    leaq    -1(%rdi), %rax          # number of strictly lower A entries
    testq   %rax, %rax
    jz      .Lscale_row

.Lk_loop:
    vbroadcastsd    (%rdx), %ymm1   # a = A[k*m + i], k > i
    xorl    %esi, %esi              # byte offset within the B rows

    testq   %rbx, %rbx
    jz      .Lupdate_scalar_test

.Lupdate_vector_loop:
    vmovupd (%rcx,%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r8,%rsi), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rsi)

    addq    $32, %rsi
    cmpq    %rbx, %rsi
    jne     .Lupdate_vector_loop

.Lupdate_scalar_test:
    cmpq    %r11, %rsi
    je      .Lnext_k

.Lupdate_scalar_loop:
    vmovsd  (%rcx,%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r8,%rsi), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rsi)

    addq    $8, %rsi
    cmpq    %r11, %rsi
    jne     .Lupdate_scalar_loop

.Lnext_k:
    addq    %r10, %rdx              # next row of A, same column
    addq    %r11, %rcx              # next row of B
    decq    %rax
    jnz     .Lk_loop

.Lscale_row:
    xorl    %esi, %esi
    testq   %rbx, %rbx
    jz      .Lscale_scalar_test

.Lscale_vector_loop:
    vmovupd (%r8,%rsi), %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rsi)

    addq    $32, %rsi
    cmpq    %rbx, %rsi
    jne     .Lscale_vector_loop

.Lscale_scalar_test:
    cmpq    %r11, %rsi
    je      .Lrow_finished

.Lscale_scalar_loop:
    vmovsd  (%r8,%rsi), %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rsi)

    addq    $8, %rsi
    cmpq    %r11, %rsi
    jne     .Lscale_scalar_loop

.Lrow_finished:
    addq    %r11, %r8               # advance to B row i+1

    # From &A[(i+1)*m + i] to &A[(i+2)*m + (i+1)]:
    # the displacement is m+1 doubles.
    leaq    8(%r9,%r10), %r9

    decq    %rdi                    # rdi is the number of rows remaining
    jnz     .Lrow_loop

    vzeroupper
    popq    %rbx
    ret

.size trmm, .-trmm
.section .note.GNU-stack,"",@progbits
