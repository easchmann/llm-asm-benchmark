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

    # Compute row stride in bytes: 8 * n
    mov     r10, rdi
    shl     r10, 3              # r10 = 8 * n

    # rax = n & -4 (number of elements to process in vector loop)
    mov     rax, rdi
    and     rax, -4

    # i = 0 (row index)
    xor     r11, r11

    .Louter:
    cmp     r11, rdi
    jge     .Ldone

    # Clear ymm2 (accumulator for dot product with y_1)
    vpxor   ymm2, ymm2, ymm2

    # Broadcast y_2[i] into ymm3
    # Address: r8 + r11*8
    vmovsd  xmm3, [r8 + r11*8]
    vbroadcastsd ymm3, xmm3

    # j = 0 (column index)
    xor     rax, rax            # Wait, we overwrote rax. Let's use a different register for j.
    # Let's re-evaluate register usage.
    # We need:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y1
    # r8 = y2
    # r9 = A_row_ptr (starts at A, advances by r10)
    # r10 = row_stride_bytes
    # r11 = i (row index)
    # r12 = vec_limit (n & -4)
    # r13 = j (column index)
    # r14 = temp?
    
    # Let's restart register assignment properly.
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, r12, r13, r14, r15
    # Actually, r12-r15 are callee-saved. We should avoid them or save/restore.
    # Let's stick to rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
    
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y1
    # r8 = y2
    # r9 = A_row_ptr
    # r10 = row_stride_bytes (8*n)
    # r11 = i (row index)
    # rax = j (column index)
    # r12 = vec_limit (n & -4) -- but r12 is callee-saved. Let's use r10 for stride and compute vec_limit in a temp?
    # We can compute vec_limit once and keep it in a register. But we have 6 args + 2 pointers/indices.
    # Args: rdi, rsi, rdx, rcx, r8, r9.
    # We need: i, j, row_ptr (can reuse r9), vec_limit, row_stride.
    # Let's use:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y1
    # r8 = y2
    # r9 = A_row_ptr
    # r10 = row_stride_bytes
    # r11 = i
    # rax = j
    # r12 = vec_limit (callee-saved, but we can save/restore if needed, or just use another reg)
    # Actually, let's just use r10 for vec_limit and compute row_stride each time? No, that's slow.
    # Let's save/restore r12 if we use it. Or use rbx? Also callee-saved.
    # Let's just compute vec_limit in r10 and row_stride in r11? No, r11 is i.
    # Let's use r12 for vec_limit and save/restore it.
    
    # Revised plan:
    # Save r12, r13? No, let's keep it simple.
    # r10 = vec_limit (n & -4)
    # r11 = i
    # rax = j
    # r9 = A_row_ptr
    # row_stride = 8 * rdi. We can compute it in r10? No, r10 is vec_limit.
    # Let's compute row_stride in a temp reg, say rbx (callee-saved). Save/restore rbx.
    
    # Let's go with:
    # Save rbx, r12.
    # rbx = row_stride_bytes
    # r12 = vec_limit
    
    push    rbx
    push    r12

    mov     r12, rdi
    and     r12, -4             # r12 = n & -4

    mov     rbx, rdi
    shl     rbx, 3              # rbx = 8 * n

    xor     r11, r11            # i = 0

    .Louter:
    cmp     r11, rdi
    jge     .Ldone

    # Clear ymm2
    vpxor   ymm2, ymm2, ymm2

    # Broadcast y_2[i]
    vmovsd  xmm3, [r8 + r11*8]
    vbroadcastsd ymm3, xmm3

    # j = 0
    xor     rax, rax

    # r9 is already pointing to A[i][0]
    # We need to reset r9 at the start of each row.
    # Wait, r9 advances. We need to set r9 = A + i * row_stride at the start of each row.
    # Or we can advance r9 by row_stride at the end of the row.
    # Let's advance r9 at the end.
    # But at the start, r9 must be correct.
    # For i=0, r9 = A.
    # For i=1, r9 = A + row_stride.
    # So we advance r9 at the end of the outer loop.

    # Vector inner loop
    .Lvec_inner:
    cmp     rax, r12
    jge     .Lscalar_inner

    # Load A[i][j..j+3]
    vmovupd ymm0, [r9 + rax*8]
    # Load y1[j..j+3]
    vmovupd ymm1, [rcx + rax*8]
    # ymm4 = A * y1
    vmulpd  ymm4, ymm0, ymm1
    # ymm2 += ymm4
    vaddpd  ymm2, ymm2, ymm4

    # Load x2[j..j+3]
    vmovupd ymm5, [rdx + rax*8]
    # ymm0 = A * y2[i] (ymm3 is broadcast)
    vmulpd  ymm0, ymm0, ymm3
    # ymm5 += ymm0
    vaddpd  ymm5, ymm5, ymm0
    # Store x2[j..j+3]
    vmovupd [rdx + rax*8], ymm5

    # Advance j by 4
    add     rax, 4
    jmp     .Lvec_inner

    .Lscalar_inner:
    # Scalar tail: j < n
    .Lscalar_loop:
    cmp     rax, rdi
    jge     .Lrow_end

    # Load A[i][j]
    vmovsd  xmm4, [r9 + rax*8]
    # Load y1[j]
    vmovsd  xmm5, [rcx + rax*8]
    # Multiply
    vmulsd  xmm4, xmm4, xmm5
    # Add to accumulator (lower 64 bits of xmm2)
    vaddsd  xmm2, xmm2, xmm4

    # x2[j] += A[i][j] * y2[i]
    # xmm0 = A[i][j] * y2[i]
    vmovsd  xmm0, [r9 + rax*8]
    vmulsd  xmm0, xmm0, xmm3
    # Load x2[j]
    vmovsd  xmm1, [rdx + rax*8]
    vaddsd  xmm1, xmm1, xmm0
    vmovsd  [rdx + rax*8], xmm1

    add     rax, 1
    jmp     .Lscalar_loop

    .Lrow_end:
    # Reduce ymm2 to scalar
    vextractf128 xmm3, ymm2, 1
    vaddpd   xmm2, xmm2, xmm3
    vshufpd  xmm3, xmm2, xmm2, 1
    vaddpd   xmm2, xmm2, xmm3

    # Add to x1[i]
    vmovsd  xmm4, [rsi + r11*8]
    vaddsd  xmm2, xmm2, xmm4
    vmovsd  [rsi + r11*8], xmm2

    # Advance to next row
    add     r11, 1
    add     r9, rbx             # Advance row pointer

    jmp     .Louter

    .Ldone:
    vzeroupper
    pop     r12
    pop     rbx
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
