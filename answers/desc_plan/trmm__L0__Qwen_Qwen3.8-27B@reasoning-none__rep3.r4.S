    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Arguments:
    # %rdi: m
    # %rsi: n
    # %xmm0: alpha
    # %rdx: A
    # %rcx: B

    movq    %rdi, %r15       # m
    movq    %rsi, %r14       # n
    movq    %rdx, %r12       # A base
    movq    %rcx, %r13       # B base

    # Broadcast alpha to YMM0
    vbroadcastsd  %xmm0, %ymm0

    # Precompute strides in bytes
    movq    %r15, %r11       # stride_A = m * 8
    shlq    $3, %r11
    movq    %r14, %r10       # stride_B = n * 8
    shlq    $3, %r10

    # Outer loop counter i
    movq    $0, %rax

.Louter:
    cmpq    %r15, %rax
    jae     .Ldone

    # i = %rax
    # k_count = m - i - 1
    movq    %r15, %rcx
    subq    %rax, %rcx
    decq    %rcx             # %rcx = number of k iterations (from m-1 down to i+1)

    # Pointer to B[i] (row i start)
    movq    %rax, %rdx
    imulq   %r14, %rdx       # rdx = i * n
    leaq    (%r13, %rdx, 8), %r11  # %r11 = B + i * n * 8 = &B[i][0]

    # Pointer to A[m-1][i]
    # addr = A + ((m-1)*m + i) * 8
    movq    %r15, %rdx
    decq    %rdx             # m-1
    imulq   %r15, %rdx       # (m-1)*m
    addq    %rax, %rdx       # (m-1)*m + i
    shlq    $3, %rdx
    leaq    (%r12, %rdx), %r9  # %r9 = &A[m-1][i]

    # j loop: process columns
    movq    %r14, %rdx       # %rdx = n (remaining columns)
    movq    $0, %r8          # %r8 = current column offset (in elements)

    # Vector part: while n >= 8
.Ljvec:
    cmpq    $8, %rdx
    jl      .Ljscal

    # Current B[i][j] pointer
    # %r11 is &B[i][0]. Offset by r8 (elements) -> r8 * 8 bytes.
    leaq    (%r11, %r8, 8), %r10  # %r10 = &B[i][j]

    # Initialize accumulator
    vpxor   %ymm1, %ymm1, %ymm1

    # Current A pointer is %r9
    # Current B[k][j] pointer for k=m-1
    # addr = B + ((m-1)*n + j) * 8
    # j = r8
    movq    %r15, %r16
    decq    %r16             # m-1
    imulq   %r14, %r16       # (m-1)*n
    addq    %r8, %r16        # (m-1)*n + j
    shlq    $3, %r16
    leaq    (%r13, %r16), %r17  # %r17 = &B[m-1][j]

    # k loop
    movq    %rcx, %r16       # k count
.Lkloop:
    testq   %r16, %r16
    je      .Lkend

    # Load A[k][i]
    vmovsd  (%r9), %xmm2
    vbroadcastsd  %xmm2, %ymm2

    # Load B[k][j..j+7]
    vmovupd (%r17), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    # Move to next k (decrement)
    subq    %r11, %r9        # A stride
    subq    %r10, %r17       # B stride
    decq    %r16
    jmp     .Lkloop

.Lkend:
    # Update B[i][j..j+7]
    vmovupd (%r10), %ymm3
    vaddpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r10)

    # Next j chunk
    addq    $8, %r8
    subq    $8, %rdx
    jmp     .Ljvec

.Ljscal:
    # Scalar tail
    # %rdx = remaining columns (0 to 7)
    jne     .Ljsbody
    jmp     .Lnexti

.Ljsbody:
    # Process one column j = r8
    leaq    (%r11, %r8, 8), %r10  # &B[i][j]

    # Reset A and B pointers for k-loop
    # A pointer: %r9
    movq    %r15, %rdx
    decq    %rdx
    imulq   %r15, %rdx
    addq    %rax, %rdx
    shlq    $3, %rdx
    leaq    (%r12, %rdx), %r9

    # B pointer: &B[m-1][j]
    movq    %r15, %rdx
    decq    %rdx
    imulq   %r14, %rdx
    addq    %r8, %rdx
    shlq    $3, %rdx
    leaq    (%r13, %rdx), %r17

    # Accumulator scalar
    vxorpd  %xmm1, %xmm1, %xmm1

    movq    %rcx, %r16
.Lksloop:
    testq   %r16, %r16
    je      .Lksend

    vmovsd  (%r9), %xmm2
    vmovupd (%r17), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1

    subq    %r11, %r9
    subq    %r10, %r17
    decq    %r16
    jmp     .Lksloop

.Lksend:
    vmovsd  (%r10), %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10)

    addq    $1, %r8
    decq    %rdx
    cmpq    $0, %rdx
    jne     .Ljsbody

.Lnexti:
    incq    %rax
    jmp     .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size trmm, .-trmm
