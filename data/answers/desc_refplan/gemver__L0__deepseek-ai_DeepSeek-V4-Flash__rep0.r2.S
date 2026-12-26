.globl gemver
.text

gemver:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack layout after 5 pushes (40 bytes):
    # rsp+48: w, rsp+56: x, rsp+64: y, rsp+72: z
    movq    48(%rsp), %r10      # w
    movq    56(%rsp), %r11      # x
    movq    64(%rsp), %rbx      # y
    movq    72(%rsp), %r12      # z

    # Save alpha and beta
    vmovapd %xmm0, %xmm8        # alpha
    vmovapd %xmm1, %xmm9        # beta

    # Save A base and compute stride in bytes (n*8)
    movq    %rsi, %r13          # r13 = A base
    movq    %rdi, %rsi          # rsi = n
    shlq    $3, %rsi            # rsi = n*8 (row stride in bytes)

    # Compute vector count = n & -4
    movq    %rdi, %r15
    andq    $-4, %r15           # r15 = n & -4

    # rdi still holds n (original), r14 will be used as row index
    # Register assignments:
    # rdi = n, rsi = stride, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # r10 = w, r11 = x, rbx = y, r12 = z, r13 = A, r14 = loop index, r15 = vec_count

    # =============================================
    # Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # =============================================
    xorq    %r14, %r14          # i = 0

.L1_row_start:
    cmpq    %rdi, %r14
    jge     .L1_done

    # Broadcast u1[i] and u2[i]
    vmovsd  (%rdx,%r14,8), %xmm2
    vbroadcastsd %xmm2, %ymm2   # u1[i] in all lanes
    vmovsd  (%r8,%r14,8), %xmm3
    vbroadcastsd %xmm3, %ymm3   # u2[i] in all lanes

    # Compute row pointer: &A[i][0] = A + i*stride
    movq    %r14, %rax
    imulq   %rsi, %rax
    addq    %r13, %rax          # rax = &A[i][0]

    # Process columns in groups of 4
    xorl    %ecx, %ecx          # j = 0
.L1_col_vec:
    cmpq    %r15, %rcx
    jge     .L1_col_tail

    # Load v1[j..j+3] (rcx is used as j, but v1 is in rcx originally - need to be careful)
    # Wait, rcx was overwritten! Save v1 pointer somewhere.
    # We still have r9 as v2, and rcx was v1 but we clobbered it. Let's use r12 for v1 temporarily.
    # Actually, let's save v1 in a callee-saved register that we haven't used for permanent data.
    # We have rbx=y, r12=z, r13=A, r14=loop, r15=vec_count. So we need to save v1.
    # Let's use r8 for u2, rcx for v1, r9 for v2 - we can't clobber rcx/r9.
    # Use rax for row pointer and r13 for A base. We need a free register for loop counter.
    # Let's use rbp (which we haven't saved) - but it's callee-saved too.
    # Better: use rbx for y, r12 for z, and we'll use r14 for row index in outer loops,
    # but in loop 1, use r14 for i and need a temporary for j. Let's use rbp for j.

    # Actually, let's just push rbp at start too and use it.
    # But we already pushed 5 regs. Let's keep it simple:
    # Use r12 for z (already loaded), rbx for y (already loaded).
    # For v1, save it on the stack or use a different approach.
    # Simplest: save v1 in a stack slot.
    # Let's allocate one stack slot: push rbp, use rbp for v1.
    # But we already did the pushes. Let's just use rbp by pushing it now.

    pushq   %rbp                  # Save rbp (6th callee-saved)
    movq    %rcx, %rbp            # rbp = v1 pointer (save it here)

    # Now stack has 48 bytes, so offsets shift by 8:
    # w at 56(%rsp), x at 64(%rsp), y at 72(%rsp), z at 80(%rsp)
    # But we already loaded w/x/y/z, so that's fine.

    # Process columns in groups of 4
    xorl    %ecx, %ecx          # j = 0 (use rcx as j since v1 is saved in rbp)
.L1_col_vec_inner:
    cmpq    %r15, %rcx
    jge     .L1_col_tail_inner

    # Load v1[j..j+3] from rbp
    vmovupd (%rbp,%rcx,8), %ymm4
    vmovupd (%r9,%rcx,8), %ymm5  # v2[j..j+3]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # Load A[i][j..j+3], add, store
    vmovupd (%rax,%rcx,8), %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%rax,%rcx,8)

    addq    $4, %rcx
    jmp     .L1_col_vec_inner

.L1_col_tail_inner:
    cmpq    %rdi, %rcx
    jge     .L1_col_done_inner

    # Scalar tail
    vmovsd  (%rbp,%rcx,8), %xmm4   # v1[j]
    vmovsd  (%r9,%rcx,8), %xmm5    # v2[j]
    vmulpd  %xmm2, %xmm4, %xmm4
    vmulpd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    vaddsd  (%rax,%rcx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rax,%rcx,8)

    incq    %rcx
    jmp     .L1_col_tail_inner

.L1_col_done_inner:
    incq    %r14
    jmp     .L1_row_start

.L1_done:
    popq    %rbp                  # Restore rbp (removes the extra push)

    # =============================================
    # Loop 2: x += beta * A^T * y
    # =============================================
    xorq    %r14, %r14          # row r = 0

.L2_row_start:
    cmpq    %rdi, %r14
    jge     .L2_done

    # Compute beta*y[r] and broadcast
    vmovsd  (%rbx,%r14,8), %xmm4
    vmulpd  %xmm9, %xmm4, %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Compute row pointer: &A[r][0]
    movq    %r14, %rax
    imulq   %rsi, %rax
    addq    %r13, %rax          # rax = &A[r][0]

    xorl    %ecx, %ecx          # c = 0
.L2_col_vec:
    cmpq    %r15, %rcx
    jge     .L2_col_tail

    # x[c..c+3] += beta*y[r]*A[r][c..c+3]
    vmovupd (%rax,%rcx,8), %ymm5   # A[r][c]
    vmovupd (%r11,%rcx,8), %ymm6   # x[c]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%rcx,8)

    addq    $4, %rcx
    jmp     .L2_col_vec

.L2_col_tail:
    cmpq    %rdi, %rcx
    jge     .L2_col_done

    vmovsd  (%rax,%rcx,8), %xmm5
    vmovsd  (%r11,%rcx,8), %xmm6
    vmulpd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%rcx,8)

    incq    %rcx
    jmp     .L2_col_tail

.L2_col_done:
    incq    %r14
    jmp     .L2_row_start

.L2_done:

    # =============================================
    # Loop 3: x += z
    # =============================================
    xorl    %ecx, %ecx

.L3_vec:
    cmpq    %r15, %rcx
    jge     .L3_tail

    vmovupd (%r12,%rcx,8), %ymm4
    vmovupd (%r11,%rcx,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rcx,8)

    addq    $4, %rcx
    jmp     .L3_vec

.L3_tail:
    cmpq    %rdi, %rcx
    jge     .L3_done

    vmovsd  (%r12,%rcx,8), %xmm4
    vaddsd  (%r11,%rcx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rcx,8)

    incq    %rcx
    jmp     .L3_tail

.L3_done:

    # =============================================
    # Loop 4: w += alpha * A * x
    # =============================================
    xorq    %r14, %r14          # i = 0

.L4_row_start:
    cmpq    %rdi, %r14
    jge     .L4_done

    # Compute row pointer: &A[i][0]
    movq    %r14, %rax
    imulq   %rsi, %rax
    addq    %r13, %rax          # rax = &A[i][0]

    # Dot product of A[i][*] with x[*]
    vxorpd  %ymm6, %ymm6, %ymm6   # accumulator

    xorl    %ecx, %ecx          # j = 0
.L4_col_vec:
    cmpq    %r15, %rcx
    jge     .L4_col_tail

    vmovupd (%rax,%rcx,8), %ymm4   # A[i][j]
    vmovupd (%r11,%rcx,8), %ymm5   # x[j]
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm6, %ymm6

    addq    $4, %rcx
    jmp     .L4_col_vec

.L4_col_tail:
    cmpq    %rdi, %rcx
    jge     .L4_col_reduce

    vmovsd  (%rax,%rcx,8), %xmm4
    vmovsd  (%r11,%rcx,8), %xmm5
    vmulpd  %xmm4, %xmm5, %xmm4
    vaddpd  %xmm4, %xmm6, %xmm6   # add scalar to low lane of vector

    incq    %rcx
    jmp     .L4_col_tail

.L4_col_reduce:
    # Horizontal sum of ymm6
    vperm2f128 $1, %ymm6, %ymm6, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vunpckhpd %ymm6, %ymm6, %ymm7
    vaddsd  %xmm7, %xmm6, %xmm6

    # w[i] += alpha * dot
    vmulpd  %xmm8, %xmm6, %xmm6
    vaddsd  (%r10,%r14,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%r10,%r14,8)

    incq    %r14
    jmp     .L4_row_start

.L4_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
