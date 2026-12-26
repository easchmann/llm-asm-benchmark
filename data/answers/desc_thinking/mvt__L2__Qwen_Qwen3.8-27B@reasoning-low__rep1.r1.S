    .globl mvt
    .type mvt, @function

mvt:
    # System V AMD64 calling convention:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Precompute n4 = n & ~3 (largest multiple of 4 <= n)
    mov    %rdi, %r14
    and    $-4, %r14

    # ============================================================
    # Part 1: x1[i] += dot(A row i, y_1)  for i = 0..n-1
    # ============================================================
    mov    $0, %r12           # i = 0
    mov    %r9, %r13          # r13 = pointer to current row in A

.Lx1_outer:
    cmp    %rdi, %r12
    jge    .Lx1_done

    vpxor  %ymm0, %ymm0, %ymm0    # vector accumulator = 0

    mov    %r13, %rbx             # rbx = pointer into current row
    mov    %rcx, %r15             # r15 = pointer into y_1
    mov    %r14, %r11             # r11 = n4 (vector elements to process)

.Lx1_vec:
    test   %r11, %r11
    jle    .Lx1_scalar_start

    vmovupd 0(%rbx), %ymm1
    vmovupd 0(%r15), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $32, %rbx
    add     $32, %r15
    sub     $4, %r11
    jmp     .Lx1_vec

.Lx1_scalar_start:
    mov    %rdi, %r11
    sub    %r14, %r11             # r11 = n - n4 (0 to 3 remaining)
    vpxor  %xmm3, %xmm3, %xmm3    # scalar accumulator = 0

.Lx1_scalar:
    test   %r11, %r11
    jle    .Lx1_scalar_done
    vmovsd  0(%rbx), %xmm1
    vmulsd  0(%r15), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    add     $8, %rbx
    add     $8, %r15
    dec     %r11
    jmp     .Lx1_scalar

.Lx1_scalar_done:
    # Horizontal sum of ymm0 = [s0, s1, s2, s3]
    vextractf128 $1, %ymm0, %xmm1        # xmm1 = [s2, s3]
    vaddpd       %xmm0, %xmm1, %xmm1     # xmm1 = [s0+s2, s1+s3]
    vshufpd      $1, %xmm1, %xmm2        # xmm2 = [s1+s3, s0+s2]
    vaddsd       %xmm1, %xmm2, %xmm2     # xmm2[0] = s0+s1+s2+s3
    vaddsd       %xmm3, %xmm2, %xmm2     # xmm2[0] += scalar_tail

    # x1[i] += result
    vaddsd  0(%rsi, %r12, 8), %xmm2, %xmm2
    vmovsd  %xmm2, 0(%rsi, %r12, 8)

    # Advance to next row
    inc     %r12
    lea     0(%r13, %rdi, 8), %r13
    jmp     .Lx1_outer

.Lx1_done:

    # ============================================================
    # Part 2: x2 = x2 + A^T * y_2
    # Process 4 columns at a time for the main body
    # ============================================================
    mov    $0, %r12           # col = 0

.Lx2_outer:
    mov    %rdi, %r11
    sub    %r12, %r11         # r11 = n - col
    cmp    $4, %r11
    jl     .Lx2_tail

    # --- Vector part: 4 columns at once ---
    vpxor  %ymm0, %ymm0, %ymm0
    mov    $0, %rbx
    lea    (%r9, %r12, 8), %r13   # r13 = &A[0*n + col] = &A[col]

.Lx2_inner:
    cmp    %rdi, %rbx
    jge    .Lx2_inner_done

    vmovupd      0(%r13), %ymm1        # A[j*n+col .. j*n+col+3]
    vmovsd       0(%r8, %rbx, 8), %xmm2  # y_2[j]
    vbroadcastsd %xmm2, %ymm2          # broadcast y_2[j] to 4 lanes
    vmulpd       %ymm2, %ymm1, %ymm1   # A_col * y_2[j]
    vaddpd       %ymm1, %ymm0, %ymm0   # acc += A_col * y_2[j]

    lea    0(%r13, %rdi, 8), %r13   # advance to next row
    inc    %rbx
    jmp    .Lx2_inner

.Lx2_inner_done:
    vmovupd 0(%rdx, %r12, 8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, 0(%rdx, %r12, 8)

    add    $4, %r12
    jmp    .Lx2_outer

    # --- Scalar tail: 1 to 3 remaining columns ---
.Lx2_tail:
    cmp    %rdi, %r12
    jge    .Ldone

    vpxor  %xmm0, %xmm0, %xmm0
    mov    $0, %rbx
    lea    (%r9, %r12, 8), %r13

.Lx2_tail_inner:
    cmp    %rdi, %rbx
    jge    .Lx2_tail_inner_done

    vmovsd  0(%r13), %xmm1
    vmulsd  0(%r8, %rbx, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    lea    0(%r13, %rdi, 8), %r13
    inc    %rbx
    jmp    .Lx2_tail_inner

.Lx2_tail_inner_done:
    vaddsd 0(%rdx, %r12, 8), %xmm0, %xmm0
    vmovsd %xmm0, 0(%rdx, %r12, 8)

    inc    %r12
    jmp    .Lx2_tail

.Ldone:
    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size mvt, .-mvt
