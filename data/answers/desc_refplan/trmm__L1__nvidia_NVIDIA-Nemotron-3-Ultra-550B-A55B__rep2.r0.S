.text
.globl trmm
.type trmm, @function
trmm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Register assignment:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    # r13 = B_row_stride = 8*n
    # r14 = A_row_stride = 8*m
    # r12 = n & -4  (vector loop limit)
    # r9  = i (row index)
    # r8  = pointer to row i of B
    # r11 = k (row index for A and B)
    # r10 = pointer to row k of B
    # rax = pointer to A[k][i]
    # rbx = j (column index)
    # ymm0 = broadcast alpha
    # ymm2 = broadcast A[k][i]
    # ymm3, ymm4 = temporaries

    movq    %rsi, %r13
    shlq    $3, %r13            # r13 = 8*n (B row stride in bytes)
    movq    %rdi, %r14
    shlq    $3, %r14            # r14 = 8*m (A row stride in bytes)

    movq    %rsi, %r12
    andq    $-4, %r12           # r12 = n & -4 (largest multiple of 4 <= n)

    vbroadcastsd %xmm0, %ymm0   # broadcast alpha to all 4 lanes of ymm0

    xorq    %r9, %r9            # i = 0
    movq    %rcx, %r8           # r8 = B (base), will become B + i*r13

.L_i_loop:
    cmpq    %rdi, %r9
    jge     .L_i_end            # if i >= m, exit

    # Initialize k = i+1
    movq    %r9, %r11
    incq    %r11                # k = i+1

    # r10 = B + k * r13
    leaq    (%rcx,%r11,8), %r10
    leaq    (%r10,%r11,8), %r10 # wait, need k * r13. r13 = 8*n, so k * 8*n.
    # Better: leaq (%rcx, %r11, 8) gives rcx + 8*r11, but we need rcx + r11 * r13.
    # Since r13 = 8*n, we can do: leaq (%rcx, %r11, 8) then multiply by n? No.
    # Let's compute correctly: r10 = rcx + r11 * r13.
    # We can use leaq with scaled index: leaq (%rcx, %r11, 8) only scales by 8.
    # So we need to compute r11 * r13. Since r13 is in a register, we can do:
    #   movq %r11, %r10
    #   imulq %r13, %r10
    #   addq %rcx, %r10
    # But that's an extra instruction. Alternatively, we can keep r13 as stride and use add in loop.
    # Let's compute initial r10 and rax with leaq using base + index*scale where scale is 1,2,4,8.
    # r13 is 8*n, not necessarily a power of two. So we cannot use scaled index directly.
    # We'll compute initial pointers with multiply.

    # Recompute initial pointers for k = i+1:
    # r10 = rcx + (i+1) * r13
    movq    %r11, %r10
    imulq   %r13, %r10
    addq    %rcx, %r10

    # rax = rdx + (i+1) * r14 + i * 8
    movq    %r11, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    addq    %r9, %rax
    addq    %r9, %rax
    addq    %r9, %rax           # rax += 3*i? Wait, we need i*8. i is in r9.
    # Actually, we can do: leaq (%rdx, %r11, 8) gives rdx + 8*r11, but we need r11*r14 + r9*8.
    # Let's do: rax = rdx + r11*r14 + r9*8.
    # We have r11 = i+1, r9 = i.
    # We'll compute with imul for r11*r14 and add r9*8.
    # Since we already did imul for r10, we can do similar for rax.
    # But we already have rax = rdx + r11*r14. Now add r9*8:
    leaq    (%rax, %r9, 8), %rax

.L_k_loop:
    cmpq    %rdi, %r11
    jge     .L_k_end            # if k >= m, exit k loop

    # Broadcast A[k][i] to ymm2
    vbroadcastsd (%rax), %ymm2

    # Vector loop over j (0 to r12-1 step 4)
    xorq    %rbx, %rbx
.L_v_loop:
    cmpq    %r12, %rbx
    jge     .L_v_end

    vmovupd (%r8, %rbx, 8), %ymm3        # load B[i][j..j+3]
    vmovupd (%r10, %rbx, 8), %ymm4       # load B[k][j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4          # ymm4 = A[k][i] * B[k][j..j+3]
    vaddpd  %ymm4, %ymm3, %ymm3          # ymm3 += ymm4
    vmovupd %ymm3, (%r8, %rbx, 8)        # store B[i][j..j+3]

    addq    $4, %rbx
    jmp     .L_v_loop
.L_v_end:

    # Scalar loop for j from r12 to n-1
    movq    %r12, %rbx
.L_s_loop:
    cmpq    %rsi, %rbx
    jge     .L_s_end

    vmovsd  (%r8, %rbx, 8), %xmm3        # load B[i][j]
    vmovsd  (%r10, %rbx, 8), %xmm4       # load B[k][j]
    vmulsd  %xmm2, %xmm4, %xmm4          # xmm4 = A[k][i] * B[k][j] (xmm2 low lane holds A[k][i])
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8, %rbx, 8)        # store B[i][j]

    incq    %rbx
    jmp     .L_s_loop
.L_s_end:

    # Advance k: k++, r10 += r13, rax += r14
    incq    %r11
    addq    %r13, %r10
    addq    %r14, %rax
    jmp     .L_k_loop
.L_k_end:

    # Scale row i by alpha
    xorq    %rbx, %rbx
.L_scale_v_loop:
    cmpq    %r12, %rbx
    jge     .L_scale_v_end

    vmovupd (%r8, %rbx, 8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8, %rbx, 8)

    addq    $4, %rbx
    jmp     .L_scale_v_loop
.L_scale_v_end:

    movq    %r12, %rbx
.L_scale_s_loop:
    cmpq    %rsi, %rbx
    jge     .L_scale_s_end

    vmovsd  (%r8, %rbx, 8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8, %rbx, 8)

    incq    %rbx
    jmp     .L_scale_s_loop
.L_scale_s_end:

    # Next i
    incq    %r9
    addq    %r13, %r8
    jmp     .L_i_loop
.L_i_end:

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
