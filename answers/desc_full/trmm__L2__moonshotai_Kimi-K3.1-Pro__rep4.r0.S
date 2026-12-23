.text
.globl trmm
.type trmm, @function

# void trmm(long m, long n, double alpha,
#           const double *A, double *B)
#
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# For row i:
#   B[i,:] = alpha * (B[i,:] + sum_{k=i+1}^{m-1} A[k,i] * B[k,:])
# Rows are processed in increasing i order, so every B[k,:] read here
# is still an unmodified input row.

trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # r12 = m
    movq    %rsi, %r13              # r13 = n
    movq    %rdx, %r14              # r14 = A
    movq    %rcx, %r15              # r15 = B

    leaq    0(,%rdi,8), %rbx        # rbx = A row stride in bytes (8*m)
    leaq    0(,%rsi,8), %rbp        # rbp = B row stride in bytes (8*n)

    vbroadcastsd %xmm0, %ymm1       # ymm1 = four copies of alpha

    xorl    %r8d, %r8d              # r8 = i = 0
    movq    %r15, %r10              # r10 = &B[i,0]
    leaq    (%r14,%rbx), %r9        # r9 = &A[i+1,i] for i = 0

.Lrow_loop:
    # Number of strictly lower-triangular entries in this column.
    movq    %r12, %rdi
    subq    %r8, %rdi
    decq    %rdi                    # rdi = m - i - 1
    testq   %rdi, %rdi
    jz      .Lscale_row

    movq    %r9, %rax               # rax = current &A[k,i]
    leaq    (%r10,%rbp), %rsi       # rsi = &B[k,0], k = i+1

.Lk_loop:
    vbroadcastsd (%rax), %ymm2      # coefficient A[k,i]

    movq    %r10, %rdx              # output/input accumulator row B[i,:]
    movq    %rsi, %rcx              # unchanged input row B[k,:]
    movq    %r13, %r11              # columns remaining

.Lupdate_vector:
    cmpq    $4, %r11
    jb      .Lupdate_scalar_test

    vmovupd (%rdx), %ymm3
    vmovupd (%rcx), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)

    addq    $32, %rdx
    addq    $32, %rcx
    subq    $4, %r11
    jmp     .Lupdate_vector

.Lupdate_scalar_test:
    testq   %r11, %r11
    jz      .Lnext_k

.Lupdate_scalar:
    vmovsd  (%rdx), %xmm3
    vmulsd  (%rcx), %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx)

    addq    $8, %rdx
    addq    $8, %rcx
    decq    %r11
    jnz     .Lupdate_scalar

.Lnext_k:
    addq    %rbx, %rax              # next A[k,i], one A row down
    addq    %rbp, %rsi              # next B row
    decq    %rdi
    jnz     .Lk_loop

.Lscale_row:
    # Multiply the completed, unscaled accumulator row by alpha.
    movq    %r10, %rdx
    movq    %r13, %r11

.Lscale_vector:
    cmpq    $4, %r11
    jb      .Lscale_scalar_test

    vmovupd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)

    addq    $32, %rdx
    subq    $4, %r11
    jmp     .Lscale_vector

.Lscale_scalar_test:
    testq   %r11, %r11
    jz      .Lnext_row

.Lscale_scalar:
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)

    addq    $8, %rdx
    decq    %r11
    jnz     .Lscale_scalar

.Lnext_row:
    addq    %rbp, %r10              # &B[i+1,0]
    leaq    8(%r9,%rbx), %r9        # &A[i+2,i+1]
    incq    %r8
    cmpq    %r12, %r8
    jb      .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmm, .-trmm
.section .note.GNU-stack,"",@progbits
