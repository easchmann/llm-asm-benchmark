.globl trmm
.text

trmm:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Broadcast alpha into ymm0
    vbroadcastsd %xmm0, %ymm0

    # r12 = n & -4 (vector count in elements)
    movq %rsi, %r12
    andq $-4, %r12

    # rbx = j (vector index)
    # r13 = i (row index)
    # r14 = i*n (offset for B row i)
    xorl %r13d, %r13d        # i = 0

row_loop:
    cmpq %rdi, %r13
    jge done

    # r14 = i*n
    movq %r13, %r14
    imulq %rsi, %r14

    # r8 = B + 8*i*n (row i)
    leaq (%rcx,%r14,8), %r8

    # r11 = k = i+1
    movq %r13, %r11
    incq %r11

k_loop:
    cmpq %rdi, %r11
    jge k_done

    # rax = A + 8*(k*m + i)
    movq %r11, %rax
    imulq %rdi, %rax         # k*m
    addq %r13, %rax          # + i
    imulq $8, %rax
    addq %rdx, %rax          # A + 8*(k*m+i)

    # Broadcast A[k][i]
    vbroadcastsd (%rax), %ymm2

    # r10 = B + 8*n*k (row k)
    movq %r11, %r10
    imulq %rsi, %r10
    leaq (%rcx,%r10,8), %r10

    # Vector part: j = 0 .. r12-1 (4 at a time)
    xorl %ebx, %ebx
vector_loop:
    cmpq %r12, %rbx
    jae scalar_loop

    vmovupd (%r8,%rbx,8), %ymm3      # B[i][j..j+3]
    vmovupd (%r10,%rbx,8), %ymm4      # B[k][j..j+3]
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq $4, %rbx
    jmp vector_loop

scalar_loop:
    # Scalar tail: j from r12 to n-1
scalar_tail:
    cmpq %rsi, %rbx
    jge next_k

    movsd (%r8,%rbx,8), %xmm3
    movsd (%r10,%rbx,8), %xmm4
    mulsd %xmm2, %xmm4       # A[k][i] * B[k][j]
    addsd %xmm4, %xmm3
    movsd %xmm3, (%r8,%rbx,8)

    incq %rbx
    jmp scalar_tail

next_k:
    incq %r11
    jmp k_loop

k_done:
    # Scale row i by alpha
    # r8 points to row i
    xorl %ebx, %ebx
scale_vector:
    cmpq %r12, %rbx
    jae scale_scalar

    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq $4, %rbx
    jmp scale_vector

scale_scalar:
    cmpq %rsi, %rbx
    jge next_row

    movsd (%r8,%rbx,8), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, (%r8,%rbx,8)

    incq %rbx
    jmp scale_scalar

next_row:
    incq %r13
    jmp row_loop

done:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
