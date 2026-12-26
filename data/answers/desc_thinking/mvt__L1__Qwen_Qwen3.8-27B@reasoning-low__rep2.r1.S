.text
.globl mvt
.type mvt, @function

mvt:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11

    movq  %rdi, %r12        # r12 = n
    movq  %rsi, %r13        # r13 = x1
    movq  %rdx, %r14        # r14 = x2
    movq  %rcx, %r15        # r15 = y_1
                            # r8  = y_2
                            # r9  = A
    leaq  (,%r12,8), %r11   # r11 = n*8 (row stride in bytes)

    # ============ Part 1: x1[i] += dot(A_row_i, y_1) ============

    vzeroall
    xorq  %rax, %rax        # i = 0
    testq %r12, %r12
    je    .part2

    movq  %r9, %rbx         # rbx = current row pointer (A)

.p1_outer:
    xorpd %xmm0, %xmm0      # dot product accumulator = 0

    movq  %r15, %rcx        # rcx = y_1 pointer
    movq  %r12, %r10        # r10 = n

    # --- main loop: 4 doubles at a time (AVX2) ---
    shrq  $2, %r10
    jz    .p1_tail

.p1_body:
    vmovupd (%rbx), %ymm1              # load 4 doubles from A row
    vmovupd (%rcx), %ymm2              # load 4 doubles from y_1
    vmulpd  %ymm2, %ymm1, %ymm1       # element-wise product
    vextractf128 $1, %ymm1, %xmm3     # upper 128 bits [c,d]
    vaddpd  %xmm3, %xmm1, %xmm1       # [a+c, b+d]
    vaddpd  %xmm1, %xmm0, %xmm0       # accumulate

    addq  $32, %rbx
    addq  $32, %rcx
    decq  %r10
    jne   .p1_body

    # --- tail: remaining n%4 elements ---
.p1_tail:
    movq  %r12, %r10
    andq  $3, %r10

.p1_tail_loop:
    vmovsd  (%rbx), %xmm1
    vmulsd  (%rcx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq  $8, %rbx
    addq  $8, %rcx
    decq  %r10
    jne   .p1_tail_loop

    # x1[i] += dot
    vaddsd  (%r13), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13)

    addq  %r11, %rbx        # advance to next row
    addq  $8, %r13          # advance to next x1 element
    incq  %rax
    cmpq  %r12, %rax
    jne   .p1_outer

.part2:
    vzeroupper              # transition out of AVX mode

    # ============ Part 2: x2[i] += sum_j A[j][i] * y_2[j] ============

    xorq  %rax, %rax

.p2_outer:
    xorpd %xmm0, %xmm0      # accumulator

    movq  %r8, %rcx         # rcx = y_2 pointer
    leaq  (,%rax,8), %r10   # r10 = i*8
    leaq  (%r9,%r10), %rbx  # rbx = A + i*8 (start of column i)

    movq  %r12, %rsi        # rsi = n (loop counter)

.p2_body:
    vmovsd  (%rbx), %xmm1
    vmulsd  (%rcx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq  %r11, %rbx        # step to next row (stride n*8)
    addq  $8, %rcx          # step to next y_2 element
    decq  %rsi
    jne   .p2_body

    # x2[i] += dot
    vaddsd  (%r14,%r10), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%r10)

    incq  %rax
    cmpq  %r12, %rax
    jne   .p2_outer

    popq  %r11
    popq  %r10
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.size mvt, .-mvt
