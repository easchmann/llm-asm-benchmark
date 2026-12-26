.globl gemver

.text
gemver:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # load stack arguments:
    # w at 8(%rsp) -> after 5 pushes, actual stack is 40 bytes so w at 48
    movq 48(%rsp), %r10   # w
    movq 56(%rsp), %r11   # x
    movq 64(%rsp), %rbx   # y
    movq 72(%rsp), %r12   # z

    # r15 = n & -4  (number of vector columns)
    mov %rdi, %r15
    and $-4, %r15

    # ---- STEP 1: update A: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    mov %rdi, %r14        # i = 0
    mov %rsi, %r13        # A row pointer = A

L1_outer:
    cmp %rdi, %r14
    jge L1_done

    # load u1[i], u2[i]
    movsd (%rdx,%r14,8), %xmm2
    movsd (%r8,%r14,8), %xmm3
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    # vector part: j = 0 .. r15-1 step 4
    xor %eax, %eax
L1_vec:
    cmp %r15, %rax
    jge L1_scalar

    # load A[i][j..j+3], v1[j..], v2[j..]
    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%rcx,%rax,8), %ymm5
    vmovupd (%r9,%rax,8), %ymm6

    vmulpd %ymm2, %ymm5, %ymm5     # u1[i]*v1[j]
    vmulpd %ymm3, %ymm6, %ymm6     # u2[i]*v2[j]
    vaddpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm6, %ymm4, %ymm4

    vmovupd %ymm4, (%r13,%rax,8)

    add $4, %rax
    jmp L1_vec

L1_scalar:
    cmp %rdi, %rax
    jge L1_next
    movsd (%r13,%rax,8), %xmm4
    movsd (%rcx,%rax,8), %xmm5
    movsd (%r9,%rax,8), %xmm6
    vfmadd231sd %xmm2, %xmm5, %xmm4   # xmm4 += u1[i]*v1[j]
    vfmadd231sd %xmm3, %xmm6, %xmm4
    movsd %xmm4, (%r13,%rax,8)
    inc %rax
    jmp L1_scalar

L1_next:
    # advance to next row
    add $8, %rdx
    add $8, %r8
    leaq (%r13,%rdi,8), %r13
    inc %r14
    jmp L1_outer

L1_done:

    # ---- STEP 2: x += beta * A^T y  (use updated A)
    mov %rdi, %r14        # row index = 0
L2_row:
    cmp %rdi, %r14
    jge L2_done

    # t = beta * y[r]
    movsd (%rbx,%r14,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # row pointer for A
    leaq (%rsi,%r14,8), %r13  # since rsi is base A
    # but we ruined r13 during step1; reinitialize base of A
    mov %rsi, %r13
    imul %rdi, %r14, %rax
    shl $3, %rax
    add %rax, %r13

    # vector part: c=0..r15-1
    xor %eax, %eax
L2_vec:
    cmp %r15, %rax
    jge L2_scalar

    vmovupd (%r13,%rax,8), %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)

    add $4, %rax
    jmp L2_vec

L2_scalar:
    cmp %rdi, %rax
    jge L2_next

    movsd (%r13,%rax,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    addsd (%r11,%rax,8), %xmm3
    movsd %xmm3, (%r11,%rax,8)

    inc %rax
    jmp L2_scalar

L2_next:
    inc %r14
    jmp L2_row

L2_done:

    # ---- STEP 3: x += z
    xor %eax, %eax
L3_vec:
    cmp %r15, %rax
    jge L3_scalar
    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    add $4, %rax
    jmp L3_vec

L3_scalar:
    cmp %rdi, %rax
    jge L3_done
    movsd (%r11,%rax,8), %xmm2
    addsd (%r12,%rax,8), %xmm2
    movsd %xmm2, (%r11,%rax,8)
    inc %rax
    jmp L3_scalar

L3_done:

    # ---- STEP 4: w += alpha * A * x   (A updated, x updated)
    xor %r14, %r14        # row index = i
L4_row:
    cmp %rdi, %r14
    jge L4_done

    # point to A row i
    mov %rsi, %r13
    mov %r14, %rax
    imul %rdi, %rax
    shl $3, %rax
    add %rax, %r13

    # vector accumulation in ymm2..ymm5 partially
    vxorpd %ymm2, %ymm2, %ymm2   # sum vector
    xor %eax, %eax
L4_vec:
    cmp %r15, %rax
    jge L4_reduce

    vmovupd (%r13,%rax,8), %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2

    add $4, %rax
    jmp L4_vec

L4_reduce:
    # horizontal sum of ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm2, %xmm3, %xmm2
    vshufpd $1, %xmm2, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2   # now xmm2[0] = sum
    movsd %xmm2, %xmm3

    # scalar tail
    cmp %rdi, %rax
    jge L4_apply
    movsd (%r13,%rax,8), %xmm4
    mulsd (%r11,%rax,8), %xmm4
    addsd %xmm4, %xmm3
    inc %rax
    jmp L4_apply

L4_apply:
    # d = total dot product in xmm3
    vmulsd %xmm0, %xmm3, %xmm3    # alpha * d
    addsd (%r10,%r14,8), %xmm3
    movsd %xmm3, (%r10,%r14,8)

    inc %r14
    jmp L4_row

L4_done:

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
