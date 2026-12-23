    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load stack arguments (w, x, y, z)
    # Offsets: original rsp + 8,16,24,32 -> now after 5 pushes → +48,56,64,72
    movq 48(%rsp), %r10        # w
    movq 56(%rsp), %r11        # x
    movq 64(%rsp), %rbx        # y
    movq 72(%rsp), %r12        # z

    # Keep alpha and beta in xmm8, xmm9 (they are volatile but we need them)
    vmovapd %xmm0, %xmm8       # alpha
    vmovapd %xmm1, %xmm9       # beta

    # Compute n & -4 for vector loop bound
    movq %rdi, %r15
    andq $-4, %r15             # r15 = largest multiple of 4 ≤ n

    # -------------------------------------------------------------
    # Step 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # -------------------------------------------------------------
    xorl %r14d, %r14d          # i = 0
    movq %rsi, %r13            # r13 = A (pointer to row 0)

.L_step1_row:
    cmpq %rdi, %r14
    jge .L_step1_done

    # Broadcast u1[i] and u2[i]
    vmovsd (%rdx,%r14,8), %xmm0
    vbroadcastsd %xmm0, %ymm2  # u1[i] broadcast
    vmovsd (%r8,%r14,8), %xmm0
    vbroadcastsd %xmm0, %ymm3  # u2[i] broadcast

    # Process columns in blocks of 4
    xorl %eax, %eax            # j = 0
.L_step1_col:
    cmpq %r15, %rax
    jge .L_step1_tail

    # load v1[j], v2[j]
    vmovupd (%rcx,%rax,8), %ymm4    # v1[j..j+3]
    vmovupd (%r9,%rax,8), %ymm5     # v2[j..j+3]

    # compute u1[i]*v1[j] + u2[i]*v2[j]
    vmulpd %ymm2, %ymm4, %ymm6
    vmulpd %ymm3, %ymm5, %ymm7
    vaddpd %ymm7, %ymm6, %ymm6

    # load A[i*n+j]
    vmovupd (%r13,%rax,8), %ymm7
    vaddpd %ymm7, %ymm6, %ymm6     # A + delta
    vmovupd %ymm6, (%r13,%rax,8)

    addq $4, %rax
    jmp .L_step1_col

.L_step1_tail:
    cmpq %rdi, %rax
    jge .L_step1_next
    # scalar tail
    vmovsd (%rcx,%rax,8), %xmm4    # v1[j]
    vmovsd (%r9,%rax,8), %xmm5     # v2[j]
    vmulpd %xmm2, %xmm4, %xmm6
    vmulpd %xmm3, %xmm5, %xmm7
    vaddpd %xmm7, %xmm6, %xmm6
    vmovsd (%r13,%rax,8), %xmm7
    vaddpd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%r13,%rax,8)
    incq %rax
    jmp .L_step1_tail

.L_step1_next:
    addq $1, %r14
    movq %rsi, %rax
    imulq %rdi, %r14
    leaq (%rsi,%r14,8), %r13    # A + i*n
    movq %rdi, %r14            # but we already incremented i; fix by saving
    # Actually adjust r13 and restore i correctly:
    movq %rdi, %r13            # placeholder; better to recompute:
    # simpler: r13 = rsi + i*n each time
    movq %r14, %rax
    decq %rax                  # undo increment
    imulq %rdi, %rax
    movq %rsi, %r13
    addq %rax, %r13
    jmp .L_step1_row

.L_step1_done:
    # restore r14 to 0? not needed for next loops; will reinit

    # -------------------------------------------------------------
    # Step 2: x[c] += beta * A^T y → for each row r: t=beta*y[r], x[c] += t*A[r][c]
    # -------------------------------------------------------------
    xorl %r14d, %r14d          # r = 0
    movq %rsi, %r13            # A row pointer

.L_step2_row:
    cmpq %rdi, %r14
    jge .L_step2_done

    # t = beta * y[r]
    vmovsd (%rbx,%r14,8), %xmm0
    vmulsd %xmm9, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm2   # t broadcast

    xorl %eax, %eax            # c = 0
.L_step2_col:
    cmpq %r15, %rax
    jge .L_step2_tail

    # load A[r][c..c+3]
    vmovupd (%r13,%rax,8), %ymm3
    # load x[c..c+3]
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd %ymm2, %ymm3, %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)

    addq $4, %rax
    jmp .L_step2_col

.L_step2_tail:
    cmpq %rdi, %rax
    jge .L_step2_next
    # scalar
    vmovsd (%r13,%rax,8), %xmm3
    vmovsd (%r11,%rax,8), %xmm4
    vmulsd %xmm2, %xmm3, %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r11,%rax,8)
    incq %rax
    jmp .L_step2_tail

.L_step2_next:
    incq %r14
    movq %rsi, %rax
    imulq %rdi, %r14
    leaq (%rsi,%r14,8), %r13
    movq %rdi, %r13
    # recompute correctly:
    movq %r14, %rax
    decq %rax
    imulq %rdi, %rax
    movq %rsi, %r13
    addq %rax, %r13
    jmp .L_step2_row

.L_step2_done:

    # -------------------------------------------------------------
    # Step 3: x[i] += z[i]
    # -------------------------------------------------------------
    xorl %eax, %eax
.L_step3_vec:
    cmpq %r15, %rax
    jge .L_step3_tail
    vmovupd (%r11,%rax,8), %ymm0
    vmovupd (%r12,%rax,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    addq $4, %rax
    jmp .L_step3_vec
.L_step3_tail:
    cmpq %rdi, %rax
    jge .L_step3_done
    vmovsd (%r11,%rax,8), %xmm0
    vmovsd (%r12,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%rax,8)
    incq %rax
    jmp .L_step3_tail
.L_step3_done:

    # -------------------------------------------------------------
    # Step 4: w[i] += alpha * dot(A_row_i, x)
    # -------------------------------------------------------------
    xorl %r14d, %r14d          # i=0
    movq %rsi, %r13            # A row pointer

.L_step4_row:
    cmpq %rdi, %r14
    jge .L_step4_done

    # zero accumulator ymm6
    vxorpd %ymm6, %ymm6, %ymm6
    xorl %eax, %eax

.L_step4_col:
    cmpq %r15, %rax
    jge .L_step4_tail
    vmovupd (%r13,%rax,8), %ymm0    # A[i][j..j+3]
    vmovupd (%r11,%rax,8), %ymm1    # x[j..j+3]
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd %ymm2, %ymm6, %ymm6
    addq $4, %rax
    jmp .L_step4_col

.L_step4_tail:
    cmpq %rdi, %rax
    jge .L_step4_reduce
    vmovsd (%r13,%rax,8), %xmm0
    vmovsd (%r11,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm2
    vaddsd %xmm2, %xmm6, %xmm6
    incq %rax
    jmp .L_step4_tail

.L_step4_reduce:
    # horizontal sum ymm6 -> xmm7
    vextractf128 $1, %ymm6, %xmm7
    vaddpd %xmm6, %xmm7, %xmm7
    vpermilpd $1, %xmm7, %xmm0
    vaddsd %xmm0, %xmm7, %xmm7    # now xmm7 = dot product (scalar)

    # w[i] += alpha * dot
    vmulsd %xmm8, %xmm7, %xmm0
    vmovsd (%r10,%r14,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%r14,8)

    incq %r14
    movq %rsi, %rax
    imulq %rdi, %r14
    leaq (%rsi,%r14,8), %r13
    movq %rdi, %r13
    # recompute
    movq %r14, %rax
    decq %rax
    imulq %rdi, %rax
    movq %rsi, %r13
    addq %rax, %r13
    jmp .L_step4_row

.L_step4_done:

    # Cleanup
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver
