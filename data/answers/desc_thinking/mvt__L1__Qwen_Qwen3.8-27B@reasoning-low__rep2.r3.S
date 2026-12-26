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

    movq  %rdi, %r12        # r12 = n
    movq  %rsi, %r13        # r13 = x1
    movq  %rdx, %r14        # r14 = x2
    movq  %rcx, %r15        # r15 = y_1
    movq  %r8, %r10         # r10 = y_2 (caller-saved, use as scratch)
    movq  %r9, %r11         # r11 = A   (caller-saved, use as scratch)
    leaq  (,%r12,8), %r8    # r8 = n*8 (row stride in bytes)

    # ============ Part 1: x1[i] += dot(A_row_i, y_1) ============

    testq %r12, %r12
    je    .part2

    movq  %r11, %rbx        # rbx = pointer to current row of A (row 0)
    movq  %r12, %rsi        # rsi = outer loop counter (n rows)

.p1_outer:
    movq  %r15, %rcx        # rcx = y_1 pointer (reset to start each row)
    xorpd %xmm0, %xmm0      # accumulator = 0
    movq  %r12, %rdx        # rdx = inner loop counter (n elements)

.p1_inner:
    movsd   (%rbx), %xmm1
    mulsd   (%rcx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rbx
    addq    $8, %rcx
    decq    %rdx
    jne     .p1_inner

    # x1[i] += dot product
    addsd   (%r13), %xmm0
    movsd   %xmm0, (%r13)
    addq    $8, %r13        # advance x1 pointer
    decq    %rsi
    jne     .p1_outer
    # rbx naturally advanced to next row (n*8 bytes processed in inner loop)

.part2:
    # ============ Part 2: x2[i] += sum_j A[j][i] * y_2[j] ============

    xorq  %rax, %rax        # i = 0
    testq %r12, %r12
    je    .done

.p2_outer:
    leaq  (,%rax,8), %rdx   # rdx = i * 8
    leaq  (%r11,%rdx), %rbx # rbx = &A[0][i]
    movq  %r10, %rcx        # rcx = y_2 pointer
    xorpd %xmm0, %xmm0      # accumulator = 0
    movq  %r12, %rsi        # rsi = inner loop counter

.p2_inner:
    movsd   (%rbx), %xmm1
    mulsd   (%rcx), %xmm1
    addsd   %xmm1, %xmm0
    addq    %r8, %rbx       # step to same column in next row
    addq    $8, %rcx
    decq    %rsi
    jne     .p2_inner

    # x2[i] += dot product
    addsd   (%r14,%rdx), %xmm0
    movsd   %xmm0, (%r14,%rdx)
    incq    %rax
    cmpq    %r12, %rax
    jne     .p2_outer

.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mvt, .-mvt
