    .text
    .globl mvt
    .type mvt, @function

mvt:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y1
    # %r8  = y2
    # %r9  = A

    movq %rdi, %r15   # r15 = n
    movq %rsi, %r14   # r14 = x1
    movq %rdx, %r13   # r13 = x2
    movq %rcx, %r12   # r12 = y1
    movq %r8,  %rbx   # rbx  = y2
    movq %r9,  %r11   # r11 = A

    movq %r15, %r10
    imulq $8, %r10    # r10 = n * 8 (byte stride for rows)

    # --- Part 1: x1 += A * y1 ---
    xorq %rcx, %rcx   # rcx = i = 0

l1_outer:
    cmpq %r15, %rcx
    jge  l1_done

    # Compute A row pointer: A + i * n * 8
    movq %rcx, %r8
    imulq %r10, %r8
    leaq (%r11, %r8), %r9  # r9 = start of row i

    # Initialize accumulator
    vpxor %ymm0, %ymm0, %ymm0

    # Inner vector loop
    movq %r15, %rdi
    shrq $2, %rdi    # rdi = n / 4
    xorq %rax, %rax  # rax = j (element offset)

l1_vec_loop:
    cmpq $0, %rdi
    jle  l1_tail

    # Address calculations
    movq %rax, %r8
    imulq $8, %r8
    leaq (%r9, %r8), %r8   # r8 = A_row + j*8
    leaq (%r12, %r8), %rdx # rdx = y1 + j*8

    vmovupd (%r8), %ymm1
    vmovupd (%rdx), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq $4, %rax
    decq %rdi
    jmp  l1_vec_loop

l1_tail:
    movq %r15, %rdx
    subq %rax, %rdx
    cmpq $0, %rdx
    jle  l1_end_row

l1_tail_loop:
    movq %rax, %r8
    imulq $8, %r8
    leaq (%r9, %r8), %r8
    leaq (%r12, %r8), %rdx

    movsd (%r8), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rax
    decq %rdx
    cmpq $0, %rdx
    jg   l1_tail_loop

l1_end_row:
    # Reduce ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    movhlps %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    # x1[i] += sum
    movq %rcx, %r8
    imulq $8, %r8
    leaq (%r14, %r8), %r8

    movsd (%r8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r8)

    incq %rcx
    jmp  l1_outer

l1_done:
    # --- Part 2: x2 += A^T * y2 ---
    # x2[i] += sum_{j=0}^{n-1} A[j*n + i] * y2[j]

    xorq %rcx, %rcx  # rcx = i = 0

l2_outer:
    cmpq %r15, %rcx
    jge  l2_done

    # Initialize accumulator
    vpxor %ymm0, %ymm0, %ymm0

    # Inner vector loop over j (rows of A)
    movq %r15, %rdi
    shrq $2, %rdi    # rdi = n / 4
    xorq %rax, %rax  # rax = j offset in elements

l2_vec_loop:
    cmpq $0, %rdi
    jle  l2_tail

    # For each of the 4 elements in the vector:
    # Element k (k=0,1,2,3) corresponds to row j = rax + k
    # A_addr = A + (rax + k) * n * 8 + rcx * 8
    # y2_addr = y2 + (rax + k) * 8

    # Element 0
    movq %rax, %r8
    addq $0, %r8     # k = 0
    imulq %r10, %r8
    movq %rcx, %r11
    imulq $8, %r11
    addq %r11, %r8
    leaq (%r11, %r8), %r8   # Wait, %r11 was A. Let's use %r11 for A base.
    # Correction: %r11 is A.
    # A + (rax + 0) * r10 + rcx * 8
    movq %rax, %r8
    imulq %r10, %r8
    movq %rcx, %r9
    imulq $8, %r9
    addq %r9, %r8
    leaq (%r11, %r8), %r8
    movsd (%r8), %xmm1

    movq %rax, %r9
    imulq $8, %r9
    leaq (%rbx, %r9), %r9
    movsd (%r9), %xmm2

    vfmadd231pd %xmm1, %xmm2, %ymm0

    # Element 1
    movq %rax, %r8
    addq $1, %r8
    imulq %r10, %r8
    movq %rcx, %r9
    imulq $8, %r9
    addq %r9, %r8
    leaq (%r11, %r8), %r8
    movsd (%r8), %xmm1

    movq %rax, %r9
    addq $1, %r9
    imulq $8, %r9
    leaq (%rbx, %r9), %r9
    movsd (%r9), %xmm2

    vfmadd231pd %xmm1, %xmm2, %ymm0

    # Element 2
    movq %rax, %r8
    addq $2, %r8
    imulq %r10, %r8
    movq %rcx, %r9
    imulq $8, %r9
    addq %r9, %r8
    leaq (%r11, %r8), %r8
    movsd (%r8), %xmm1

    movq %rax, %r9
    addq $2, %r9
    imulq $8, %r9
    leaq (%rbx, %r9), %r9
    movsd (%r9), %xmm2

    vfmadd231pd %xmm1, %xmm2, %ymm0

    # Element 3
    movq %rax, %r8
    addq $3, %r8
    imulq %r10, %r8
    movq %rcx, %r9
    imulq $8, %r9
    addq %r9, %r8
    leaq (%r11, %r8), %r8
    movsd (%r8), %xmm1

    movq %rax, %r9
    addq $3, %r9
    imulq $8, %r9
    leaq (%rbx, %r9), %r9
    movsd (%r9), %xmm2

    vfmadd231pd %xmm1, %xmm2, %ymm0

    addq $4, %rax
    decq %rdi
    jmp  l2_vec_loop

l2_tail:
    movq %r15, %rdx
    subq %rax, %rdx
    cmpq $0, %rdx
    jle  l2_end_row

l2_tail_loop:
    # j = rax
    # A_addr = A + j*n*8 + i*8
    movq %rax, %rdx
    imulq %r10, %rdx    # rdx = j * n * 8
    movq %rcx, %r8
    imulq $8, %r8       # r8 = i * 8
    addq %r8, %rdx
    leaq (%r11, %rdx), %rdx  # rdx = A[j*n + i]

    # y2_addr = rbx + rax*8
    movq %rax, %r8
    imulq $8, %r8
    leaq (%rbx, %r8), %r8

    movsd (%rdx), %xmm1
    movsd (%r8), %xmm2
    vfmadd231pd %xmm1, %xmm2, %ymm0

    incq %rax
    decq %rdx
    cmpq $0, %rdx
    jg   l2_tail_loop

l2_end_row:
    # Reduce ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    movhlps %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    # x2[i] += sum
    movq %rcx, %r8
    imulq $8, %r8
    leaq (%r13, %r8), %r8

    movsd (%r8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r8)

    incq %rcx
    jmp  l2_outer

l2_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size mvt, .-mvt
