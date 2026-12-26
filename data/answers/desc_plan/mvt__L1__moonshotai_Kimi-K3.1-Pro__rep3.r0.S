    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    # r10 = largest multiple of 4 not exceeding n
    movq    %rdi, %r10
    andq    $-4, %r10

    # r11 = number of rows remaining
    movq    %rdi, %r11

.Lmvt_row:
    # Accumulator for the x1 row dot product.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax                    # j = 0

    # y2[r] is invariant throughout this row.
    vbroadcastsd (%r8), %ymm3

    testq   %r10, %r10
    je      .Lmvt_reduce

.Lmvt_vector:
    # Load A[r][j..j+3] once and use it for both outputs.
    vmovupd (%r9,%rax,8), %ymm1

    # Accumulate A[r][j..j+3] * y1[j..j+3] for x1[r].
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # x2[j..j+3] += A[r][j..j+3] * y2[r].
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)

    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lmvt_vector

.Lmvt_reduce:
    # Reduce the four accumulated lanes to xmm0's low lane.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Handle the remaining zero through three columns.
    cmpq    %rdi, %rax
    jae     .Lmvt_store_x1

.Lmvt_scalar:
    vmovsd  (%r9,%rax,8), %xmm1

    vmulsd  (%rcx,%rax,8), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lmvt_scalar

.Lmvt_store_x1:
    # Add this row's completed sum to the input value of x1[r].
    vaddsd  (%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)

    # Advance to the next matrix row, x1 element, and y2 element.
    leaq    (%r9,%rdi,8), %r9
    addq    $8, %rsi
    addq    $8, %r8

    decq    %r11
    jne     .Lmvt_row

    vzeroupper
    ret
    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
