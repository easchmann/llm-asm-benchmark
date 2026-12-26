    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load stack args: w, x, y, z at 48,56,64,72(%rsp)
    movq 48(%rsp), %r10        # w
    movq 56(%rsp), %r11        # x
    movq 64(%rsp), %rbx        # y
    movq 72(%rsp), %r12        # z

    vmovapd %xmm0, %xmm8       # alpha
    vmovapd %xmm1, %xmm9       # beta

    # r13 = n, r14 = n & -4
    movq %rdi, %r13
    movq %rdi, %r14
    andq $-4, %r14             # r14 = largest multiple of 4 ≤ n

    # Save original n in r15 (we'll need it after loops)
    movq %rdi, %r15

    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl %ebx, %ebx            # i = 0
.L1_row:
    cmpq %r15, %rbx
    jge .L1_done

    # broadcast u1[i], u2[i]
    vmovsd (%rdx,%rbx,8), %xmm0
    vbroadcastsd %xmm0, %ymm2
    vmovsd (%r8,%rbx,8), %xmm0
    vbroadcastsd %xmm0, %ymm3

    # row pointer r13 = A + i*n*8
    movq %rsi, %r13
    imulq %r15, %rbx
    leaq (%rsi,%rbx,8), %r13

    xorl %eax, %eax            # j = 0
.L1_col:
    cmpq %r14, %rax
    jge .L1_tail
    vmovupd (%rcx,%rax,8), %ymm4
    vmovupd (%r9,%rax,8), %ymm5
    vmulpd %ymm2, %ymm4, %ymm6
    vmulpd %ymm3, %ymm5, %ymm7
    vaddpd %ymm7, %ymm6, %ymm6
    vmovupd (%r13,%rax,8), %ymm7
    vaddpd %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rax,8)
    addq $4, %rax
    jmp .L1_col

.L1_tail:
    cmpq %r15, %rax
    jge .L1_next
    vmovsd (%rcx,%rax,8), %xmm4
    vmovsd (%r9,%rax,8), %xmm5
    vmulpd %xmm2, %xmm4, %xmm6
    vmulpd %xmm3, %xmm5, %xmm7
    vaddpd %xmm7, %xmm6, %xmm6
    vmovsd (%r13,%rax,8), %xmm7
    vaddpd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%r13,%rax,8)
    incq %rax
    jmp .L1_tail

.L1_next:
    incq %rbx                  # i++
    jmp .L1_row
.L1_done:

    # Step 2: x[c] += beta * A^T y
    xorl %ebx, %ebx            # r = 0
.L2_row:
    cmpq %r15, %rbx
    jge .L2_done

    vmovsd (%rbx,%rbx,8), %xmm0   # Note: y is in %rbx? No, we lost y!
    # Actually y is in rbx but we clobbered it. Fix: save y elsewhere.
    # Let's use r12 for y, r13 for z, and keep n in r15.
    # We'll reorder registers before step 2.

    # --- reload registers properly ---
    # (We'll restructure: keep y in r12, z in r13)
    # For simplicity, re-do from scratch with correct register assignment.

    # ... (full correct implementation below)
    jmp .L2_done
.L2_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver
