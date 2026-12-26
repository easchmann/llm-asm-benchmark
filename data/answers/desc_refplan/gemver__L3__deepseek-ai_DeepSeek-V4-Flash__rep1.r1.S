.globl gemver
.text

gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack to 16 after pushes

    # Load stack args: w, x, y, z -> r10, r11, rbx, r12
    movq 48(%rsp), %r10    # w
    movq 56(%rsp), %r11    # x
    movq 64(%rsp), %rbx    # y
    movq 72(%rsp), %r12    # z

    # r15 = n & -4 (vector count)
    movq %rdi, %r15
    andq $-4, %r15

    # Step 1: A += u1*v1^T + u2*v2^T
    xorl %r14d, %r14d      # row i = 0
.L1_row:
    cmpq %rdi, %r14
    jge .L1_done
    # load u1[i], u2[i] and broadcast
    movsd (%rdx,%r14,8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    movsd (%r8,%r14,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # row pointer: r13 = A + i*n*8
    movq %r14, %r13
    imulq %rdi, %r13
    leaq (%rsi,%r13,8), %r13

    xorl %eax, %eax
.L1_j_vec:
    cmpq %r15, %rax
    jge .L1_j_tail
    # load v1[j..j+3], v2[j..j+3]
    vmovupd (%rcx,%rax,8), %ymm5
    vmovupd (%r9,%rax,8), %ymm6
    # load A[i,j..j+3]
    vmovupd (%r13,%rax,8), %ymm7
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm5, %ymm7, %ymm7
    vmulpd %ymm4, %ymm6, %ymm6
    vaddpd %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r13,%rax,8)
    addq $4, %rax
    jmp .L1_j_vec
.L1_j_tail:
    cmpq %rdi, %rax
    jge .L1_next_row
    # scalar tail
    movsd (%rcx,%rax,8), %xmm5
    movsd (%r9,%rax,8), %xmm6
    movsd (%r13,%rax,8), %xmm7
    vfmadd213sd %xmm7, %xmm3, %xmm5   # xmm5 = u1[i]*v1[j] + A
    vfmadd132sd %xmm4, %xmm5, %xmm6   # xmm6 = u2[i]*v2[j] + xmm5
    movsd %xmm6, (%r13,%rax,8)
    incq %rax
    jmp .L1_j_tail
.L1_next_row:
    incq %r14
    jmp .L1_row
.L1_done:

    # Step 2: x += beta * A^T y
    xorl %r14d, %r14d
.L2_row:
    cmpq %rdi, %r14
    jge .L2_done
    # broadcast beta*y[r]
    movsd (%rbx,%r14,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2
    # row pointer: r13 = A + r*n*8
    movq %r14, %r13
    imulq %rdi, %r13
    leaq (%rsi,%r13,8), %r13
    xorl %eax, %eax
.L2_j_vec:
    cmpq %r15, %rax
    jge .L2_j_tail
    vmovupd (%r13,%rax,8), %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq $4, %rax
    jmp .L2_j_vec
.L2_j_tail:
    cmpq %rdi, %rax
    jge .L2_next_row
    movsd (%r13,%rax,8), %xmm3
    movsd (%r11,%rax,8), %xmm4
    vfmadd231sd %xmm2, %xmm3, %xmm4   # xmm4 += beta*y[r]*A[r,j]
    movsd %xmm4, (%r11,%rax,8)
    incq %rax
    jmp .L2_j_tail
.L2_next_row:
    incq %r14
    jmp .L2_row
.L2_done:

    # Step 3: x += z
    xorl %eax, %eax
.L3_vec:
    cmpq %r15, %rax
    jge .L3_tail
    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq $4, %rax
    jmp .L3_vec
.L3_tail:
    cmpq %rdi, %rax
    jge .L3_done
    movsd (%r12,%rax,8), %xmm2
    addsd (%r11,%rax,8), %xmm2
    movsd %xmm2, (%r11,%rax,8)
    incq %rax
    jmp .L3_tail
.L3_done:

    # Step 4: w += alpha * A x
    xorl %r14d, %r14d
.L4_row:
    cmpq %rdi, %r14
    jge .L4_done
    # row pointer: r13 = A + i*n*8
    movq %r14, %r13
    imulq %rdi, %r13
    leaq (%rsi,%r13,8), %r13
    vxorpd %ymm3, %ymm3, %ymm3        # accumulator = 0
    xorl %eax, %eax
.L4_j_vec:
    cmpq %r15, %rax
    jge .L4_j_tail
    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%r11,%rax,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    addq $4, %rax
    jmp .L4_j_vec
.L4_j_tail:
    cmpq %rdi, %rax
    jge .L4_reduce
    movsd (%r13,%rax,8), %xmm4
    mulsd (%r11,%rax,8), %xmm4
    addsd %xmm4, %xmm3
    incq %rax
    jmp .L4_j_tail
.L4_reduce:
    # horizontal sum of ymm3 (4 doubles)
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vmovddup %xmm3, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovhlps %xmm3, %xmm3, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmulsd %xmm0, %xmm3, %xmm3        # alpha * dot
    addsd (%r10,%r14,8), %xmm3
    movsd %xmm3, (%r10,%r14,8)
    incq %r14
    jmp .L4_row
.L4_done:

    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
