    .text
    .globl gemver
    .type gemver, @function

# Register usage plan:
# rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
# xmm0 = alpha, xmm1 = beta
# Stack after pushes:
#   0(%rsp) = r15, 8(%rsp) = r14, 16(%rsp) = r13, 24(%rsp) = r12, 32(%rsp) = rbx
#   40(%rsp) = return address
#   So: 48(%rsp) = w, 56(%rsp) = x, 64(%rsp) = y, 72(%rsp) = z
#
# We'll use:
#   r10 = w, r11 = x, rbx = y, r12 = z (after loading from stack)
#   r13 = n (saved), r14 = row/column index temp, r15 = inner loop temp
#   We'll also need to keep n around: we'll store it in r13
#   We'll keep A in rsi, u1 in rdx, v1 in rcx, u2 in r8, v2 in r9

gemver:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load pointer arguments from stack
    movq 48(%rsp), %r10       # w
    movq 56(%rsp), %r11       # x
    movq 64(%rsp), %rbx       # y
    movq 72(%rsp), %r12       # z

    # Save n in r13
    movq %rdi, %r13

    # Save alpha and beta in lower parts of xmm (they will stay there)
    # We'll use xmm0 for alpha and xmm1 for beta throughout
    # But we need to be careful with xmm0/xmm1 across calls - we don't call anything,
    # so they remain valid.

    # Compute n rounded down to multiple of 4: r14 = n & ~3
    movq %r13, %r14
    andq $-4, %r14            # r14 = n - (n % 4)

    # ===== Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] =====
    # rdi will be reused as row index i
    xorl %edi, %edi           # i = 0
.L1_row:
    cmpq %r13, %rdi
    jge .L1_done

    # Broadcast u1[i] into ymm2, u2[i] into ymm3
    vbroadcastsd (%rdx,%rdi,8), %ymm2
    vbroadcastsd (%r8,%rdi,8), %ymm3

    # Compute row pointer: A + i*n
    movq %rdi, %r15
    imulq %r13, %r15
    leaq (%rsi,%r15,8), %r15  # r15 = &A[i][0]

    # Column loop (vector part, 4 at a time)
    xorl %ecx, %ecx           # j = 0
.L1_col_vec:
    cmpq %r14, %rcx
    jge .L1_col_tail
    vmovupd (%rcx,%r15,8), %ymm4      # A[i][j..j+3]
    vmovupd (%rcx,%r9,8), %ymm5       # v2[j..j+3]  (v2 is in r9)
    vmovupd (%rcx,%r13,8), %ymm6      # Wait - this is wrong! I need v1. v1 is in rcx, but I'm using rcx as index.
    # Let me be more careful. I had v1 in rcx, but I used rcx as loop counter.
    # I need to free up a register. Let me move v1 to a safe place.
    # I'll use r12? No, r12 is z. I'll put v1 somewhere else.
    # I'll reload v1 from its original position. But v1 was passed in rcx.
    # I'll save v1 on the stack (push it) before starting loop 1.
    # Actually, I'll just use r15 for the row pointer, and I'll use r9 for v2.
    # For v1, I'll use a different approach: I'll use r15 for row, and I'll use
    # a different register for v1. Since I have r10 (w), r11 (x), rbx (y), r12 (z),
    # r13 (n), r14 (vector limit), I still have r9 (v2) and I need r8 (u2).
    # I have rcx (v1) and rdx (u1). I need to use rcx as loop counter.
    # I'll save v1 in a callee-saved register that I haven't used: since I've pushed
    # rbx, r12, r13, r14, r15, I can use rbp? No, let me just save v1 on the stack
    # temporarily, or better: I'll move v1 to a different register now.

    # Actually, the cleanest fix: at the start, before loop 1, move v1 (rcx) to r15
    # and keep r15 as v1 throughout. Then use rdi as row index, rsi as A.
    # Let me restructure.

    # I'll use: rdi = row i, rsi = A, rdx = u1, rcx = saved v1 (to be loaded)
    # For the inner column loop, I'll use r8 = u2, r9 = v2, and for index I'll use rax.
    # Let me just be very explicit now and rewrite the function cleanly.

    # ---------- NEW CLEAN APPROACH ----------
    # After saving callee-saved:
    # r10 = w, r11 = x, rbx = y, r12 = z
    # r13 = n, r14 = n&~3
    # I will keep: rdi = n (original), rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # But I need a general-purpose register for row/column indices.
    # I'll use: rax for row index, r15 for column index (and also for dot products).
    # This works.

    # Let me start over.

    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq 48(%rsp), %r10   # w
    movq 56(%rsp), %r11   # x
    movq 64(%rsp), %rbx   # y
    movq 72(%rsp), %r12   # z

    # Keep n in r13, A in rsi, u1 in rdx, v1 in rcx, u2 in r8, v2 in r9
    movq %rdi, %r13       # n
    # alpha and beta stay in xmm0 and xmm1

    # Compute n & ~3
    movq %r13, %r14
    andq $-4, %r14

    # ===== Loop 1 =====
    xorl %eax, %eax       # i = 0
.L1_row:
    cmpq %r13, %rax
    jge .L1_done

    # Broadcast u1[i] -> ymm2, u2[i] -> ymm3
    vbroadcastsd (%rdx,%rax,8), %ymm2
    vbroadcastsd (%r8,%rax,8), %ymm3

    # Compute row pointer: A + i*n
    movq %rax, %r15
    imulq %r13, %r15
    leaq (%rsi,%r15,8), %r15   # r15 = &A[i][0]

    # Column loop: j = 0
    xorl %r15d, %r15d  # careful: r15d zeroes upper 32 bits, but we need full 64-bit for address
    # Let me use a different register for column index: use %r9? No, r9 is v2.
    # Use %r10? No, r10 is w. Let me use %r11? No, r11 is x.
    # Use %rbx? No, rbx is y. Use %r12? No, r12 is z.
    # I have r13 (n), r14 (limit), r15 (row pointer free after computing it? No, I need it).
    # Let me use %rdi for column index (since n is in r13 now).
    # But rdi is not callee-saved, so that's fine.
    xorl %edi, %edi       # j = 0
.L1_col_vec:
    cmpq %r14, %rdi       # compare j with limit
    jge .L1_col_tail

    # Load v1[j..j+3] from (%rcx,%rdi,8) - rcx is v1
    vmovupd (%rcx,%rdi,8), %ymm4
    vmovupd (%r9,%rdi,8), %ymm5      # v2[j..j+3]
    vmovupd (%r15,%rdi,8), %ymm6     # A[i][j..j+3]

    vmulpd %ymm4, %ymm2, %ymm4       # u1[i]*v1[j..]
    vmulpd %ymm5, %ymm3, %ymm5       # u2[i]*v2[j..]
    vaddpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm6, %ymm6

    vmovupd %ymm6, (%r15,%rdi,8)

    addq $4, %rdi
    jmp .L1_col_vec

.L1_col_tail:
    cmpq %r13, %rdi
    jge .L1_next_row
.L1_col_tail_loop:
    movsd (%rcx,%rdi,8), %xmm4    # v1[j]
    movsd (%r9,%rdi,8), %xmm5     # v2[j]
    movsd (%r15,%rdi,8), %xmm6    # A[i][j]

    vfmadd231sd %xmm4, %xmm2, %xmm6
    vfmadd231sd %xmm5, %xmm3, %xmm6
    movsd %xmm6, (%r15,%rdi,8)

    incq %rdi
    cmpq %r13, %rdi
    jl .L1_col_tail_loop

.L1_next_row:
    incq %rax
    jmp .L1_row

.L1_done:

    # ===== Loop 2: x[c] += beta * sum_j A[j][c] * y[j] =====
    # We'll do: for each row j, x[0..n-1] += (beta*y[j]) * A[j][0..n-1]
    # Use rax as row index (j), rdi as column index
    vbroadcastsd %xmm1, %ymm7      # ymm7 = beta broadcast

    xorl %eax, %eax       # j = 0
.L2_row:
    cmpq %r13, %rax
    jge .L2_done

    # broadcast beta*y[j]
    vbroadcastsd (%rbx,%rax,8), %ymm2
    vmulpd %ymm7, %ymm2, %ymm2     # ymm2 = beta*y[j]

    # Compute row pointer: A + j*n
    movq %rax, %r15
    imulq %r13, %r15
    leaq (%rsi,%r15,8), %r15

    # Column loop: c = 0
    xorl %edi, %edi
.L2_col_vec:
    cmpq %r14, %rdi
    jge .L2_col_tail
    vmovupd (%r15,%rdi,8), %ymm3     # A[j][c..c+3]
    vmovupd (%r11,%rdi,8), %ymm4     # x[c..c+3]
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rdi,8)
    addq $4, %rdi
    jmp .L2_col_vec

.L2_col_tail:
    cmpq %r13, %rdi
    jge .L2_next_row
.L2_col_tail_loop:
    movsd (%r15,%rdi,8), %xmm3
    movsd (%r11,%rdi,8), %xmm4
    vfmadd231sd %xmm3, %xmm2, %xmm4
    movsd %xmm4, (%r11,%rdi,8)
    incq %rdi
    cmpq %r13, %rdi
    jl .L2_col_tail_loop

.L2_next_row:
    incq %rax
    jmp .L2_row

.L2_done:

    # ===== Loop 3: x[i] += z[i] =====
    xorl %eax, %eax
.L3_vec:
    cmpq %r14, %rax
    jge .L3_tail
    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq $4, %rax
    jmp .L3_vec
.L3_tail:
    cmpq %r13, %rax
    jge .L3_done
.L3_tail_loop:
    movsd (%r11,%rax,8), %xmm2
    movsd (%r12,%rax,8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r11,%rax,8)
    incq %rax
    cmpq %r13, %rax
    jl .L3_tail_loop
.L3_done:

    # ===== Loop 4: w[i] += alpha * dot(A[i], x) =====
    vbroadcastsd %xmm0, %ymm8      # ymm8 = alpha broadcast

    xorl %eax, %eax       # i = 0
.L4_row:
    cmpq %r13, %rax
    jge .L4_done

    # Compute row pointer: A + i*n
    movq %rax, %r15
    imulq %r13, %r15
    leaq (%rsi,%r15,8), %r15

    # Vector dot product accumulator
    vxorpd %ymm10, %ymm10, %ymm10   # acc = 0
    # Scalar tail accumulator
    vxorpd %xmm9, %xmm9, %xmm9       # tail_sum = 0

    xorl %edi, %edi       # j = 0
.L4_col_vec:
    cmpq %r14, %rdi
    jge .L4_col_tail
    vmovupd (%r15,%rdi,8), %ymm2     # A[i][j..j+3]
    vmovupd (%r11,%rdi,8), %ymm3     # x[j..j+3]
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm10, %ymm10
    addq $4, %rdi
    jmp .L4_col_vec

.L4_col_tail:
    cmpq %r13, %rdi
    jge .L4_reduce
.L4_col_tail_loop:
    movsd (%r15,%rdi,8), %xmm2
    movsd (%r11,%rdi,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm9, %xmm9
    incq %rdi
    cmpq %r13, %rdi
    jl .L4_col_tail_loop

.L4_reduce:
    # Reduce ymm10 (4 doubles) to scalar in xmm10[0]
    vextractf128 $1, %ymm10, %xmm11
    vaddpd %xmm11, %xmm10, %xmm10
    vpermilpd $1, %xmm10, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10   # xmm10[0] = vector sum

    # Add scalar tail
    vaddsd %xmm9, %xmm10, %xmm10    # total dot product in xmm10[0]

    # w[i] += alpha * dot
    movsd (%r10,%rax,8), %xmm2
    vfmadd231sd %xmm10, %xmm8, %xmm2
    movsd %xmm2, (%r10,%rax,8)

    incq %rax
    jmp .L4_row

.L4_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size gemver, .-gemver
