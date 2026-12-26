    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movl    %edi, %ebx          # n
    movq    %rsi, %r12          # x1
    movq    %rdx, %r13          # x2
    movq    %rcx, %r14          # y_1
    movq    %r8,  %r15          # y_2
    movq    %r9,  %rax          # A

    # Save A and y_2 for second loop
    pushq   %r9                 # A
    pushq   %r8                 # y_2

    # Compute row stride in bytes: n * 8
    movl    %ebx, %ecx
    shll    $3, %ecx            # ecx = n * 8

    # ===== First loop: x1 += A * y_1 =====
    # i = 0
    xorl    %edi, %edi          # i

.Lloop1:
    cmpl    %ebx, %edi
    jge     .Lend1

    # Compute row pointer: A + i * n * 8
    movl    %edi, %esi
    imull   %ecx, %esi          # esi = i * n * 8
    addq    %rax, %rsi          # rsi = &A[i*n]

    # Compute pointer to x1[i]
    movl    %edi, %r8d
    shll    $3, %r8d
    addq    %r12, %r8           # r8 = &x1[i]

    # Sum accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Zero the leftover scalar accumulator
    xorpd   %xmm1, %xmm1

    # Vector loop: j = 0 to n/4*4
    movl    %ebx, %r9d
    shrl    $2, %r9d
    testl   %r9d, %r9d
    jz      .Lscalar1

    movl    %r9d, %r10d
.Lvloop1:
    vmovupd (%rsi), %ymm2       # A[i*n .. i*n+3]
    vmovupd (%r14), %ymm3       # y_1[j .. j+3]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %r14
    subl    $1, %r10d
    jnz     .Lvloop1

    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm1

.Lscalar1:
    # Remaining scalar elements
    movl    %ebx, %r10d
    andl    $3, %r10d
    testl   %r10d, %r10d
    jz      .Ldone1

.Lsloop1:
    vmovsd  (%rsi), %xmm2
    vmovsd  (%r14), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $8, %rsi
    addq    $8, %r14
    subl    $1, %r10d
    jnz     .Lsloop1

.Ldone1:
    # x1[i] += dot
    vmovsd  (%r8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8)

    addl    $1, %edi
    jmp     .Lloop1

.Lend1:
    # Restore A and y_2 for second loop
    popq    %r8                 # y_2
    popq    %rax                # A

    # Reset y_2 pointer (r8 was overwritten)
    movq    %r15, %r8           # y_2 = r15 (saved)

    # ===== Second loop: x2 += A^T * y_2 =====
    # For each j (column of A, which is row of A^T):
    #   x2[j] += sum_i A[i*n+j] * y_2[i]
    # Equivalent: for each i, add y_2[i] * A[i*n+j] to x2[j]

    # We'll do it as: for j in 0..n-1: compute dot product of
    # column j of A with y_2.
    # But that's slow due to strided access.
    # Better: loop over i, and for each i, vectorize x2[j] += A[i*n+j]*y_2[i]

    # i = 0
    xorl    %edi, %edi

.Lloop2:
    cmpl    %ebx, %edi
    jge     .Lend2

    # Row pointer: A + i * n * 8
    movl    %edi, %esi
    imull   %ecx, %esi          # esi = i * n * 8
    addq    %rax, %rsi          # rsi = &A[i*n]

    # Scalar: s = y_2[i]
    movl    %edi, %r10d
    shll    $3, %r10d
    addq    %r15, %r10          # r10 = &y_2[i]
    vbroadcastsd (%r10), %ymm2  # ymm2 = s,s,s,s

    # Vector loop over columns j
    movl    %ebx, %r9d
    shrl    $2, %r9d
    testl   %r9d, %r9d
    jz      .Lscalar2

    movq    %r13, %r11          # r11 = &x2[0]
    movl    %r9d, %r10d

.Lvloop2:
    vmovupd (%rsi), %ymm3       # A[i*n .. i*n+3]
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%r11), %ymm3, %ymm3
    vmovupd %ymm3, (%r11)
    addq    $32, %rsi
    addq    $32, %r11
    subl    $1, %r10d
    jnz     .Lvloop2

.Lscalar2:
    # Remaining scalar columns
    movl    %ebx, %r10d
    andl    $3, %r10d
    testl   %r10d, %r10d
    jz      .Ldone2

    # Compute pointer to x2[n - remaining]
    movl    %ebx, %r11d
    subl    %r10d, %r11d
    shll    $3, %r11d
    addq    %r13, %r11          # r11 = &x2[n - remaining]

    # Load scalar s
    movl    %edi, %r9d
    shll    $3, %r9d
    addq    %r15, %r9
    vmovsd  (%r9), %xmm4

.Lsloop2:
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  (%r11), %xmm3, %xmm3
    vmovsd  %xmm3, (%r11)
    addq    $8, %rsi
    addq    $8, %r11
    subl    $1, %r10d
    jnz     .Lsloop2

.Ldone2:
    addl    $1, %edi
    jmp     .Lloop2

.Lend2:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mvt, .-mvt
