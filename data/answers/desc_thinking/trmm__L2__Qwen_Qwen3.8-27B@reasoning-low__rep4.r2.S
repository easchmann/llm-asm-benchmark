    .text
    .globl trmm
    .type trmm, @function

trmm:
    push   %r15
    push   %r14
    push   %r13
    push   %r12
    push   %rbp

    mov    %rdi, %r12          # r12 = m
    mov    %rsi, %r13          # r13 = n
    # %rdx = A, %rcx = B, %xmm0 = alpha

    # Broadcast alpha to ymm0
    vbroadcastsd %xmm0, %ymm0

    # r14 = n / 4
    mov    %r13, %r14
    shr    $2, %r14

    # ===== Outer loop: i = 0 to m-1 =====
    xor    %r8, %r8
.Louter:
    cmp    %r12, %r8
    jge    .Ldone

    # r15 = &B[i][0]
    mov    %r8, %r11
    imul   %r13, %r11
    shl    $3, %r11
    lea    (%rcx,%r11), %r15

    # ===== SIMD column loop =====
    xor    %r10, %r10
.Ljloop:
    cmp    %r14, %r10
    jge    .Ltail_start

    # r9 = j4 * 32 (byte offset within a row for this 4-double group)
    imul   $32, %r10, %r9

    # acc = B[i][group] * alpha
    vmovupd %ymm1, (%r15,%r9)
    vmulpd  %ymm0, %ymm1, %ymm1

    # k-loop: k = i+1 to m-1
    lea    (%r8,1), %r11
.Lkloop:
    cmp    %r12, %r11
    jge    .Lkdone

    # A[k][i] at byte offset (k*m + i) * 8
    mov    %r11, %rbp
    imul   %r12, %rbp
    add    %r8, %rbp
    shl    $3, %rbp
    movsd  %xmm2, (%rdx,%rbp)

    # Broadcast A[k][i] to ymm2
    vbroadcastsd %xmm2, %ymm2

    # B[k][group] at byte offset k*n*8 + j4*32
    mov    %r11, %rbp
    imul   %r13, %rbp
    shl    $3, %rbp
    lea    (%rbp,%r9), %rbp
    vmovupd %ymm3, (%rcx,%rbp)

    # acc += A[k][i] * B[k][group]
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    inc    %r11
    jmp    .Lkloop
.Lkdone:
    # Store result
    vmovupd %ymm1, (%r15,%r9)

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
    movsd  %xmm1, (%r15,%r10,8)
    mulsd  %xmm0, %xmm1

    # k-loop
    lea    (%r8,1), %r11
.Ltail_k:
    cmp    %r12, %r11
    jge    .Ltail_kdone

    # A[k][i] at (k*m + i) * 8
    mov    %r11, %rbp
    imul   %r12, %rbp
    add    %r8, %rbp
    shl    $3, %rbp
    movsd  %xmm2, (%rdx,%rbp)

    # B[k][j] at (k*n + j) * 8
    mov    %r11, %rbp
    imul   %r13, %rbp
    add    %r10, %rbp
    shl    $3, %rbp
    movsd  %xmm3, (%rcx,%rbp)

    # acc += A[k][i] * B[k][j]
    mulsd  %xmm3, %xmm2
    addsd  %xmm2, %xmm1

    inc    %r11
    jmp    .Ltail_k
.Ltail_kdone:
    # Store result
    movsd  %xmm1, (%r15,%r10,8)

    inc    %r10
    jmp    .Ltail

.Lnext_i:
    inc    %r8
    jmp    .Louter

.Ldone:
    vzeroupper
    pop    %rbp
    pop    %r12
    pop    %r13
    pop    %r14
    pop    %r15
    ret

    .size trmm, .-trmm
