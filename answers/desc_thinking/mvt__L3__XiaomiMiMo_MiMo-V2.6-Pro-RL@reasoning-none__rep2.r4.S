    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Cross-loop preserved registrations:
    #   r15 = n
    #   r14 = A base / row cursor seed
    #   r13 = y_2 base
    #   r12 = y_1 base
    #   rbx = x2 base
    #   rax = row stride = n*8
    movq %rdi, %r15
    movq %r9,  %r14
    movq %r8,  %r13
    movq %rcx, %r12
    movq %rdx, %rbx
    movq %rdi, %rax
    shlq $3, %rax               # rax = n*8 bytes per row

    # =========================================================
    # Loop 1: x1 += A * y_1
    #   for i in 0..n-1:
    #     x1[i] += sum_{j=0}^{n-1} A[i*n+j] * y_1[j]
    # =========================================================
    movq %r15, %r8              # r8 = rows remaining
    movq %r14, %r11             # r11 = A row cursor
    movq %rsi, %r10             # r10 = x1 cursor

.L1_row:
    testq %r8, %r8
    jz .L1_done

    # vector accumulators (4 lanes each) + scalar lane
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4   # scalar accumulator in lane 0

    movq %r15, %rdi             # rdi = j remaining
    movq %r11, %rsi             # rsi = A inner cursor
    movq %r12, %rcx             # rcx = y_1 inner cursor

.L1_col:
    cmpq $16, %rdi
    jb .L1_col8

    vmovupd (%rsi),    %ymm5
    vmovupd (%rcx),    %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm5
    vmovupd 32(%rcx), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm5
    vmovupd 64(%rcx), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm5
    vmovupd 96(%rcx), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    addq $128, %rsi
    addq $128, %rcx
    subq $16, %rdi
    jmp .L1_col

.L1_col8:
    cmpq $8, %rdi
    jb .L1_col4

    vmovupd (%rsi),    %ymm5
    vmovupd (%rcx),    %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm5
    vmovupd 32(%rcx), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1

    addq $64, %rsi
    addq $64, %rcx
    subq $8, %rdi

.L1_col4:
    cmpq $4, %rdi
    jb .L1_col1

    vmovupd (%rsi),    %ymm5
    vmovupd (%rcx),    %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0

    addq $32, %rsi
    addq $32, %rcx
    subq $4, %rdi

.L1_col1:
    testq %rdi, %rdi
    jz .L1_reduce

    vmovsd (%rsi), %xmm5
    vmovsd (%rcx), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4

    addq $8, %rsi
    addq $8, %rcx
    decq %rdi
    jmp .L1_col1

.L1_reduce:
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm5
    vaddpd %xmm5, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm5
    vaddsd %xmm5, %xmm0, %xmm0

    vaddsd %xmm4, %xmm0, %xmm0
    vaddsd (%r10), %xmm0, %xmm0
    vmovsd %xmm0, (%r10)

    addq $8, %r10
    addq %rax, %r11
    decq %r8
    jmp .L1_row

.L1_done:

    # =========================================================
    # Loop 2: x2 += A^T * y_2   (computed row-wise)
    #   for i in 0..n-1:
    #     for j in 0..n-1:
    #       x2[j] += A[i*n+j] * y_2[i]
    # =========================================================
    movq %r15, %r8              # r8 = i (rows) remaining
    movq %r14, %r11             # r11 = A row cursor (reset to base)
    movq %r13, %rcx             # rcx = y_2 cursor

.L2_row:
    testq %r8, %r8
    jz .L2_done

    vbroadcastsd (%rcx), %ymm0
    addq $8, %rcx

    movq %r15, %rdi             # rdi = j remaining
    movq %r11, %rsi             # rsi = A inner cursor
    movq %rbx, %r9              # r9 = x2 cursor (reset to base)

.L2_col:
    cmpq $4, %rdi
    jb .L2_col1

    vmovupd (%rsi), %ymm5
    vmulpd %ymm0, %ymm5, %ymm5
    vaddpd (%r9), %ymm5, %ymm5
    vmovupd %ymm5, (%r9)

    addq $32, %rsi
    addq $32, %r9
    subq $4, %rdi
    jmp .L2_col

.L2_col1:
    testq %rdi, %rdi
    jz .L2_row_end

    vmovsd (%rsi), %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vaddsd (%r9), %xmm5, %xmm5
    vmovsd %xmm5, (%r9)

    addq $8, %rsi
    addq $8, %r9
    decq %rdi
    jmp .L2_col1

.L2_row_end:
    addq %rax, %r11
    decq %r8
    jmp .L2_row

.L2_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
