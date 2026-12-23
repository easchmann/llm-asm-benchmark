    .file   "mvt.S"
    .text
    .globl  mvt
    .type   mvt, @function

mvt:
    # Arguments (System V):
    #   rdi = n
    #   rsi = x1
    #   rdx = x2
    #   rcx = y_1
    #   r8  = y_2
    #   r9  = A

    # We use: rbx, r12 as callee-saved (but plan says only caller-saved... let's stick to plan)
    # Plan says: only caller-saved registers are used; nothing is saved.
    # Let me re-read plan: "Only caller-saved registers are used; nothing is saved."
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11
    # Callee-saved: rbx, rbp, r12-r15
    #
    # Plan uses: r9 (A pointer), r10 (i), r11 (j), rax (n&-4)
    # r10, r11, rax are caller-saved. r9 is caller-saved.
    # So we can use r10 for i, r11 for j, rax for vec_limit.
    #
    # But wait, the plan says r9 is used as pointer to current row and advances.
    # r9 is an input argument register (caller-saved), so we can clobber it.
    # r10, r11, rax are all caller-saved, so no need to save anything.

    # r10 = i (row index)
    xor     r10d, r10d

    # rax = vec_limit = n & -4
    mov     rax, rdi
    and     rax, -4

    # r9 already points to A (row 0 start)
    # Row stride = 8 * n, but we compute it each iteration or precompute?
    # We'll use r11 for j, and compute stride on the fly using rdi * 8

    .Louter:
    cmp     r10, rdi
    jge     .Ldone

    # Clear ymm2 (accumulator for dot product with y_1)
    vpxor   ymm2, ymm2, ymm2

    # Broadcast y_2[i] into ymm3
    # Address: r8 + r10*8
    vmovsd  xmm3, 8(r8, r10, 1)
    vbroadcastsd ymm3, xmm3

    # r11 = j (column index), start at 0
    xor     r11d, r11d

    # Vector inner loop: process 4 doubles at a time
    .Lvec_inner:
    cmp     r11, rax
    jge     .Lscalar_inner

    # Load A[i][j..j+3]
    vmovupd ymm0, 8(r9, r11, 1)
    # Load y1[j..j+3]
    vmovupd ymm1, 8(rcx, r11, 1)
    # ymm4 = A * y1
    vmulpd  ymm4, ymm0, ymm1
    # ymm2 += ymm4
    vaddpd  ymm2, ymm2, ymm4

    # Load x2[j..j+3]
    vmovupd ymm5, 8(rdx, r11, 1)
    # ymm0 = A * y2[i] (ymm3 is broadcast of y2[i])
    vmulpd  ymm0, ymm0, ymm3
    # ymm5 += ymm0
    vaddpd  ymm5, ymm5, ymm0
    # Store x2[j..j+3]
    vmovupd 8(rdx, r11, 1), ymm5

    # Advance j by 4
    add     r11, 4
    jmp     .Lvec_inner

    .Lscalar_inner:
    # Scalar tail: j < n
    .Lscalar_loop:
    cmp     r11, rdi
    jge     .Lrow_end

    # Load A[i][j]
    vmovsd  xmm4, 8(r9, r11, 1)
    # Load y1[j]
    vmovsd  xmm5, 8(rcx, r11, 1)
    # Multiply
    vmulsd  xmm4, xmm4, xmm5
    # Add to accumulator (lower 64 bits of xmm2)
    vaddsd  xmm2, xmm2, xmm4

    # x2[j] += A[i][j] * y2[i]
    # xmm0 = A[i][j] * y2[i]
    vmovsd  xmm0, 8(r9, r11, 1)
    vmulsd  xmm0, xmm0, xmm3
    # Load x2[j]
    vmovsd  xmm1, 8(rdx, r11, 1)
    vaddsd  xmm1, xmm1, xmm0
    vmovsd  8(rdx, r11, 1), xmm1

    add     r11, 1
    jmp     .Lscalar_loop

    .Lrow_end:
    # Reduce ymm2 to scalar
    # Sum the 4 lanes:
    vextractf128 xmm3, ymm2, 1
    vaddpd   xmm2, xmm2, xmm3
    vshufpd  xmm3, xmm2, xmm2, 1
    vaddpd   xmm2, xmm2, xmm3

    # Add to x1[i]
    vmovsd  xmm4, 8(rsi, r10, 1)
    vaddsd  xmm2, xmm2, xmm4
    vmovsd  8(rsi, r10, 1), xmm2

    # Advance to next row
    add     r10, 1
    # Advance r9 by 8*n
    mov     r11, rdi
    shl     r11, 3
    add     r9, r11

    jmp     .Louter

    .Ldone:
    vzeroupper
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
