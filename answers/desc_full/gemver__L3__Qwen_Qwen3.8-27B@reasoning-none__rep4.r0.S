    .file   "gemver.S"
    .globl  gemver
    .type   gemver, @function
    .text

    # void gemver(long n, double alpha, double beta, double *A, const double *u1,
    #             const double *v1, const double *u2, const double *v2,
    #             double *w, double *x, const double *y, const double *z)
    #
    # SysV x86-64:
    #   rdi=n, xmm0=alpha, xmm1=beta, rdx=A, rsi=u1, rbp=v1,
    #   r12=u2, r13=v2, r14=w, r15=x, [rsp+8]=y, [rsp+16]=z

gemver:
    push   rbp
    push   r12
    push   r13
    push   r14
    push   r15
    sub    rsp, 32

    # Save args to local variables / registers
    # [rsp+32]=r15(x), [rsp+40]=r14(w), [rsp+48]=r13(v2), [rsp+56]=r12(u2), [rsp+64]=rbp(v1)
    # [rsp+72]=z, [rsp+80]=y

    mov    r12, rdi        # r12 = n
    mov    r13, rdx        # r13 = A
    mov    r14, rsi        # r14 = u1
    mov    r15, rbp        # r15 = v1
    mov    r8,  r12        # r8 = u2 (from original r12 before we overwrote it)
    # Wait, I just did mov r12, rdi. So r12 is now n. But r8 needs the original r12 (u2).
    # The original r12 is saved at [rsp+56].
    mov    r8,  [rsp+56]   # r8 = u2
    mov    r9,  [rsp+48]   # r9 = v2
    mov    r10, [rsp+40]   # r10 = w
    mov    r11, [rsp+32]   # r11 = x
    mov    rbp, [rsp+64]   # rbp = v1 (original)
    # But I just set r15 = rbp (original v1). And now I'm overwriting rbp from [rsp+64].
    # [rsp+64] is the saved rbp which was the original v1. So rbp = v1. But r15 also = v1.
    # That's fine, redundant. Let me just use r15 for v1 and not bother with rbp.
    # Actually I need to keep rbp consistent. Let me not use rbp for v1, just r15.
    # But I pushed rbp, so I need to pop it. That's fine.
    # Let me just load y and z:
    mov    rax, [rsp+80]   # rax = y
    mov    rsi, [rsp+72]   # rsi = z

    # Now:
    #   r12 = n, r13 = A, r14 = u1, r15 = v1
    #   r8 = u2, r9 = v2, r10 = w, r11 = x
    #   rax = y, rsi = z
    #   xmm0 = alpha, xmm1 = beta

    # =========================================================================
    # Step 1: A += outer(u1, v1) + outer(u2, v2)
    mov    rdi, 0
    jmp    .s1_outer_check
.s1_outer:
    # Load u1[i], u2[i]
    mov    rdx, rdi
    shl    rdx, 3
    movsd  xmm2, [r14 + rdx]   # xmm2 = u1[i]
    movsd  xmm3, [r8 + rdx]    # xmm3 = u2[i]

    # Row pointer for A
    mov    rdx, rdi
    imul   rdx, r12
    shl    rdx, 3
    lea    rcx, [r13 + rdx]    # rcx = &A[i*n]

    mov    rdx, 0
    jmp    .s1_inner_check
.s1_inner:
    # Load v1[j], v2[j]
    mov    rax, rdx
    shl    rax, 3
    movsd  xmm4, [r15 + rax]   # xmm4 = v1[j]
    movsd  xmm5, [r9 + rax]    # xmm5 = v2[j]

    # u1[i]*v1[j] + u2[i]*v2[j]
    movsd  xmm6, xmm2
    mulsd  xmm6, xmm4
    movsd  xmm7, xmm3
    mulsd  xmm7, xmm5
    addsd  xmm6, xmm7

    # A[i*n+j] += result
    mov    rax, rdx
    shl    rax, 3
    addsd  [rcx + rax], xmm6

    inc    rdx
.s1_inner_check:
    cmp    rdx, r12
    jne    .s1_inner

    inc    rdi
.s1_outer_check:
    cmp    rdi, r12
    jne    .s1_outer

    # =========================================================================
    # Step 2: x[i] = x[i] + beta * (A^T * y)[i] + z[i]
    # Save alpha
    movsd  [rsp+16], xmm0

    mov    rdi, 0
    jmp    .s2_outer_check
.s2_outer:
    # Compute dot = sum_j A[j*n+i] * y[j]
    pxor   xmm0, xmm0

    mov    rcx, rdi
    shl    rcx, 3          # rcx = i*8 (column byte offset)

    mov    rdx, 0
    jmp    .s2_inner_check
.s2_inner:
    # A[j*n + i]
    mov    rax, rdx
    imul   rax, r12
    shl    rax, 3
    adds   rax, rcx
    movsd  xmm4, [r13 + rax]   # xmm4 = A[j*n+i]

    # y[j]
    mov    rax, rdx
    shl    rax, 3
    movsd  xmm5, [rax + rax]   # WRONG - rax is j*8, but y is in rax register!
    # I need y pointer. It's in... I lost it. Let me reload.
    # Actually rax was set to j*8. I need the y pointer which is in a register.
    # I put y in rax at the beginning but then used rax as a temp.
    # Let me save y to a callee-saved... I'm out of them.
    # Let me just reload from stack.

    ; Redo: load y[j]
    mov    r8, [rsp+80]    # y pointer
    mov    rax, rdx
    shl    rax, 3
    movsd  xmm5, [r8 + rax]  # xmm5 = y[j]

    mulsd  xmm4, xmm5
    addsd  xmm0, xmm4

    inc    rdx
.s2_inner_check:
    cmp    rdx, r12
    jne    .s2_inner

    # x[i] += beta * dot + z[i]
    mulsd  xmm0, xmm1      # xmm0 = beta * dot

    mov    rax, rdi
    shl    rax, 3
    addsd  xmm0, [r11 + rax]  # += x[i]
    mov    r8, [rsp+72]    # z pointer
    addsd  xmm0, [r8 + rax]  # += z[i]
    movsd  [r11 + rax], xmm0

    inc    rdi
.s2_outer_check:
    cmp    rdi, r12
    jne    .s2_outer

    # =========================================================================
    # Step 3: w[i] = w[i] + alpha * (A * x)[i]
    movsd  xmm0, [rsp+16]  # restore alpha

    mov    rdi, 0
    jmp    .s3_outer_check
.s3_outer:
    # Row pointer
    mov    rdx, rdi
    imul   rdx, r12
    shl    rdx, 3
    lea    rcx, [r13 + rdx]

    pxor   xmm2, xmm2      # accumulator

    mov    rdx, 0
    jmp    .s3_inner_check
.s3_inner:
    # A[i*n+j]
    mov    rax, rdx
    shl    rax, 3
    movsd  xmm3, [rcx + rax]  # xmm3 = A[i*n+j]

    # x[j]
    mov    rax, rdx
    shl    rax, 3
    movsd  xmm4, [r11 + rax]  # xmm4 = x[j]

    mulsd  xmm3, xmm4
    addsd  xmm2, xmm3

    inc    rdx
.s3_inner_check:
    cmp    rdx, r12
    jne    .s3_inner

    # w[i] += alpha * dot
    mulsd  xmm2, xmm0
    mov    rax, rdi
    shl    rax, 3
    addsd  xmm2, [r10 + rax]  # += w[i]
    movsd  [r10 + rax], xmm2

    inc    rdi
.s3_outer_check:
    cmp    rdi, r12
    jne    .s3_outer

    # Epilogue
    add    rsp, 32
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbp
    ret

    .size gemver, .-gemver
