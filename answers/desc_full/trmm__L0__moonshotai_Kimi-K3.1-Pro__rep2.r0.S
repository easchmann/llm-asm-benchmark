.text
.globl trmm
.type trmm, @function

trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # System V arguments:
    #   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    movq    %rsi, %r13              # r13 = n
    movq    %rdx, %r14              # r14 = current column's first used A element
    movq    %rcx, %r15              # r15 = B[i,0]
    movq    %rdi, %r9               # r9 = number of rows still to process

    leaq    (,%rdi,8), %rbx         # rbx = m * sizeof(double)
    leaq    (,%rsi,8), %rbp         # rbp = n * sizeof(double)
    addq    %rbx, %r14              # initially &A[m] = &A[1*m + 0]

    vbroadcastsd %xmm0, %ymm15      # all four lanes contain alpha

.Lrow_loop:
    # For row i, process k = i+1, ..., m-1.  B rows after i are still
    # unmodified, so they can be used directly as inputs.
    movq    %r9, %rdx
    decq    %rdx                    # rdx = m-i-1
    jz      .Lscale_row

    movq    %r14, %r10              # r10 = &A[(i+1)*m + i]
    leaq    (%r15,%rbp,1), %r11     # r11 = &B[i+1,0]

.Lk_loop:
    vbroadcastsd (%r10), %ymm1      # A[k,i]

    movq    %r15, %rdi              # destination: B[i,j]
    movq    %r11, %rsi              # source:      B[k,j]
    movq    %r13, %rcx              # elements remaining in this row

    cmpq    $4, %rcx
    jb      .Lupdate_scalar_test

    .p2align 4
.Lupdate_vector:
    vmovupd (%rdi), %ymm2
    vmulpd  (%rsi), %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)

    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lupdate_vector

.Lupdate_scalar_test:
    testq   %rcx, %rcx
    jz      .Lupdate_k_done

.Lupdate_scalar:
    vmovsd  (%rdi), %xmm2
    vmulsd  (%rsi), %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)

    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lupdate_scalar

.Lupdate_k_done:
    addq    %rbx, %r10              # next element in this column of A
    addq    %rbp, %r11              # next row of B
    decq    %rdx
    jnz     .Lk_loop

.Lscale_row:
    # B[i,j] = alpha * B[i,j] for the entire row.
    movq    %r15, %rdi
    movq    %r13, %rcx

    cmpq    $4, %rcx
    jb      .Lscale_scalar_test

    .p2align 4
.Lscale_vector:
    vmovupd (%rdi), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)

    addq    $32, %rdi
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lscale_vector

.Lscale_scalar_test:
    testq   %rcx, %rcx
    jz      .Lrow_done

.Lscale_scalar:
    vmovsd  (%rdi), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)

    addq    $8, %rdi
    decq    %rcx
    jnz     .Lscale_scalar

.Lrow_done:
    addq    %rbp, %r15              # advance to B[i+1,0]

    # The next row's first used A element is (m+1) doubles later:
    # &A[(i+2)*m + (i+1)] - &A[(i+1)*m + i] = m+1.
    leaq    8(%r14,%rbx,1), %r14

    decq    %r9
    jnz     .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %rbx
    popq    %rbp
    ret

.size trmm, .-trmm
.section .note.GNU-stack,"",@progbits
