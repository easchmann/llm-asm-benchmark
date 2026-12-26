	.text
	.globl trmm
	.type trmm, @function

trmm:
    push   %r15
    push   %r14
    push   %r13
    push   %r12

    mov    %rdi, %r12          # r12 = m
    mov    %rsi, %r13          # r13 = n
    # %rdx = A, %rcx = B, %xmm0 = alpha

    # Broadcast alpha to ymm0: [alpha, alpha, alpha, alpha]
    vshufpd   $0x00, %xmm0, %xmm0, %xmm0
    vinsertf128 $1, %ymm0, %xmm0, %ymm0

    # r14 = n / 4 (number of 4-wide SIMD groups)
    mov    %r13, %r14
    shr    $2, %r14

    # ===== Outer loop: i = 0 to m-1 =====
    xor    %r8, %r8            # r8 = i
.Louter:
    cmp    %r12, %r8
    jge    .Ldone

    # r15 = &B[i][0]
    mov    %r8, %r11
    imul   %r13, %r11          # r11 = i * n
    shl    $3, %r11            # r11 = i * n * 8
    lea    (%rcx,%r11), %r15

    # ===== SIMD column loop: j4 = 0 to n/4 - 1 =====
    xor    %r10, %r10
.Ljloop:
    cmp    %r14, %r10
    jge    .Ltail_start

    # acc = B[i][j4*4 .. j4*4+3] * alpha
    vmovupd %ymm1, (%r15,%r10,32)
    vmulpd  %ymm0, %ymm1, %ymm1

    # k-loop: k = i+1 to m-1
    lea    (%r8,1), %r11
.Lkloop:
    cmp    %r12, %r11
    jge    .Lkdone

    # Load A[k][i] at byte offset (k*m + i) * 8
    mov    %r11, %r9
    imul   %r12, %r9           # r9 = k * m
    add    %r8, %r9            # r9 = k * m + i
    shl    $3, %r9
    movsd  %xmm2, (%rdx,%r9)

    # Broadcast A[k][i] to ymm2
    vshufpd  $0x00, %xmm2, %xmm2, %xmm2
    vinsertf128 $1, %ymm2, %xmm2, %ymm2

    # Load B[k][j4*4 .. j4*4+3] at byte offset (k*n + j4*4) * 8
    mov    %r11, %r9
    imul   %r13, %r9           # r9 = k * n
    lea    (%r9,%r10,4), %r9   # r9 = k*n + j4*4
    shl    $3, %r9
    vmovupd %ymm3, (%rcx,%r9)

    # acc += A[k][i] * B[k][j4*4 .. j4*4+3]
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    inc    %r11
    jmp    .Lkloop
.Lkdone:
    # Store B[i][j4*4 .. j4*4+3]
    vmovupd %ymm1, (%r15,%r10,32)

    inc    %r10
    jmp    .Ljloop

    # ===== Scalar tail: columns (n/4)*4 to n-1 =====
.Ltail_start:
    vzeroupper
    mov    %r14, %r10
    shl    $2, %r10            # r10 = first tail column index
.Ltail:
    cmp    %r13, %r10
    jge    .Lnext_i

    # acc = B[i][j] * alpha
    lea    (%r15,%r10,8), %r9
    movsd  %xmm1, (%r9)
    mulsd  %xmm0, %xmm1

    # k-loop
    lea    (%r8,1), %r11
.Ltail_k:
    cmp    %r12, %r11
    jge    .Ltail_kdone

    # A[k][i]
    mov    %r11, %r9
    imul   %r12, %r9
    add    %r8, %r9
    shl    $3, %r9
    movsd  %xmm2, (%rdx,%r9)

    # B[k][j] at byte offset (k*n + j) * 8
    mov    %r11, %r9
    imul   %r13, %r9
    lea    (%r9,%r10,1), %r9
    shl    $3, %r9
    movsd  %xmm3, (%rcx,%r9)

    # acc += A[k][i] * B[k][j]
    mulsd  %xmm3, %xmm2
    addsd  %xmm2, %xmm1

    inc    %r11
    jmp    .Ltail_k
.Ltail_kdone:
    # Store B[i][j]
    movsd  %xmm1, (%r15,%r10,8)

    inc    %r10
    jmp    .Ltail

.Lnext_i:
    inc    %r8
    jmp    .Louter

.Ldone:
    vzeroupper
    pop    %r12
    pop    %r13
    pop    %r14
    pop    %r15
    ret

	.size trmm, .-trmm
