.globl gemver
.text

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack: after 5 pushes, args w,x,y,z at 48,56,64,72
    movq    48(%rsp), %r10      # w
    movq    56(%rsp), %r11      # x
    movq    64(%rsp), %rbx      # y
    movq    72(%rsp), %r12      # z

    vmovapd %xmm0, %xmm8        # alpha
    vmovapd %xmm1, %xmm9        # beta

    movq    %rdi, %rsi          # rsi = n
    shlq    $3, %rsi            # rsi = n*8 (row stride in bytes)

    movq    %rdi, %r15
    andq    $-4, %r15           # r15 = n & -4 (vector count)

    # Save A base in r13 (we'll keep row pointer in r14? No, we'll use r14 as row index, and row ptr = A_base + r14*rsi)
    movq    %rsi, %r14          # temporarily store stride
    movq    %rdi, %rbx          # keep n in rbx? but rbx is used for y. We'll use separate.

    # Better: r13 = A base, r14 = row index, r15 = vec count, rsi = stride
    movq    %rdi, %r14          # save n somewhere? Actually we'll keep n in rdi until needed.

    # Also we need v1 base (rcx) and v2 base (r9) later.

    # But r13 must be original A. So:
    movq    %rsi, %r13          # this is A pointer (first argument)
    # Actually first argument A is in rsi? No, it's in rsi originally, but we used rsi for stride.
    # Let's set: r13 = original A pointer (which was passed in rsi). Since we already used rsi for n*8, that overwrote A.
    # Need to reorder: copy A from rsi before destroying it. Let's do that at start.

    # Rewrite start properly:

    # Re-do beginning correctly:

    # (Starting fresh)
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    48(%rsp), %r10      # w
    movq    56(%rsp), %r11      # x
    movq    64(%rsp), %rbx      # y
    movq    72(%rsp), %r12      # z

    vmovapd %xmm0, %xmm8        # alpha
    vmovapd %xmm1, %xmm9        # beta

    # Save A pointer before destroying rsi
    movq    %rsi, %r13          # r13 = A base
    movq    %rdi, %rsi          # rsi = n
    shlq    $3, %rsi            # rsi = n*8 (row stride)
    movq    %rdi, %r15
    andq    $-4, %r15           # r15 = vec count

    # -------------------------------------------------
    # Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # -------------------------------------------------
    xorq    %r14, %r14          # i = 0
.L_row1:
    cmpq    %rdi, %r14
    jge     .L_end1

    vmovsd  (%rdx,%r14,8), %xmm2
    vbroadcastsd %xmm2, %ymm2   # u1[i]
    vmovsd  (%r8,%r14,8), %xmm3
    vbroadcastsd %xmm3, %ymm3   # u2[i]

    xorl    %eax, %eax          # j = 0
.L_col1_vec:
    cmpq    %r15, %rax
    jge     .L_col1_tail
    vmovupd (%rcx,%rax,8), %ymm4   # v1[j]
    vmovupd (%r9,%rax,8), %ymm5    # v2[j]
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd (%r13,%r14,8), %ymm5   # but row offset = r14*rsi + rax*8
    # Need base+row*stride+col*8
    # Compute row_start = r13 + r14*rsi
    # Use another reg: we can use r8? no, r8 is u2. Use r12 (z) temporarily.
    movq    %r13, %r12
    imulq   %r14, %r12          # r12 = r13? no, we want row offset
    # Actually r12 = r14 * rsi (stride) then add r13
    movq    %r14, %r12
    imulq   %rsi, %r12
    addq    %r13, %r12
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd (%r12,%rax,8), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .L_col1_vec

.L_col1_tail:
    cmpq    %rdi, %rax
    jge     .L_col1_done
    vmovsd  (%rcx,%rax,8), %xmm4
    vmovsd  (%r9,%rax,8), %xmm5
    vmulpd  %xmm4, %xmm2, %xmm4
    vmulpd  %xmm5, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    movq    %r14, %r12
    imulq   %rsi, %r12
    addq    %r13, %r12
    vaddsd  (%r12,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r12,%rax,8)
    incq    %rax
    jmp     .L_col1_tail

.L_col1_done:
    incq    %r14
    jmp     .L_row1
.L_end1:

    # -------------------------------------------------
    # Loop 2: x += beta * A^T * y
    # -------------------------------------------------
    xorq    %r14, %r14          # row r = 0
.L_row2:
    cmpq    %rdi, %r14
    jge     .L_end2

    vmovsd  (%rbx,%r14,8), %xmm4
    vmulpd  %xmm9, %xmm4, %xmm4   # beta*y[r]
    vbroadcastsd %xmm4, %ymm4

    xorl    %eax, %eax
.L_col2_vec:
    cmpq    %r15, %rax
    jge     .L_col2_tail
    movq    %r14, %r12
    imulq   %rsi, %r12
    addq    %r13, %r12          # row ptr
    vmovupd (%r12,%rax,8), %ymm5   # A[r][c]
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd (%r11,%rax,8), %ymm6   # x[c]
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .L_col2_vec

.L_col2_tail:
    cmpq    %rdi, %rax
    jge     .L_col2_done
    movq    %r14, %r12
    imulq   %rsi, %r12
    addq    %r13, %r12
    vmovsd  (%r12,%rax,8), %xmm5
    vmulpd  %xmm4, %xmm5, %xmm5
    vaddsd  (%r11,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%rax,8)
    incq    %rax
    jmp     .L_col2_tail

.L_col2_done:
    incq    %r14
    jmp     .L_row2
.L_end2:

    # -------------------------------------------------
    # Loop 3: x += z
    # -------------------------------------------------
    xorl    %eax, %eax
.L_vec3:
    cmpq    %r15, %rax
    jge     .L_tail3
    vmovupd (%r12,%rax,8), %ymm4
    vmovupd (%r11,%rax,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .L_vec3
.L_tail3:
    cmpq    %rdi, %rax
    jge     .L_end3
    vmovsd  (%r12,%rax,8), %xmm4
    vaddsd  (%r11,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)
    incq    %rax
    jmp     .L_tail3
.L_end3:

    # -------------------------------------------------
    # Loop 4: w += alpha * A * x
    # -------------------------------------------------
    xorq    %r14, %r14          # i = 0
.L_row4:
    cmpq    %rdi, %r14
    jge     .L_end4

    # dot product of row i with x
    vxorpd  %ymm6, %ymm6, %ymm6   # accumulator
    xorl    %eax, %eax
.L_col4_vec:
    cmpq    %r15, %rax
    jge     .L_col4_tail
    movq    %r14, %r12
    imulq   %rsi, %r12
    addq    %r13, %r12
    vmovupd (%r12,%rax,8), %ymm4   # A[i][j]
    vmovupd (%r11,%rax,8), %ymm5   # x[j]
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm6, %ymm6
    addq    $4, %rax
    jmp     .L_col4_vec
.L_col4_tail:
    cmpq    %rdi, %rax
    jge     .L_col4_reduce
    movq    %r14, %r12
    imulq   %rsi, %r12
    addq    %r13, %r12
    vmovsd  (%r12,%rax,8), %xmm4
    vmovsd  (%r11,%rax,8), %xmm5
    vmulpd  %xmm4, %xmm5, %xmm4
    vaddpd  %xmm4, %xmm6, %xmm6
    incq    %rax
    jmp     .L_col4_tail

.L_col4_reduce:
    # horizontal sum of ymm6 lanes
    vperm2f128 $1, %ymm6, %ymm6, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vunpckhpd %ymm6, %ymm6, %ymm7
    vaddsd  %xmm7, %xmm6, %xmm6

    # w[i] += alpha * dot
    vmulpd  %xmm8, %xmm6, %xmm6
    vaddsd  (%r10,%r14,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%r10,%r14,8)

    incq    %r14
    jmp     .L_row4
.L_end4:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
