.globl gemver
.type gemver, @function

.text

gemver:
    # Save callee-saved registers
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack layout (after pushes):
    # rbp+16 = w, rbp+24 = x, rbp+32 = y, rbp+40 = z

    # Arguments (System V):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2

    # Save floating-point arguments in stack (so we can use xmm0/xmm1 freely)
    subq  $16, %rsp
    movsd %xmm0, 0(%rsp)   # save alpha
    movsd %xmm1, 8(%rsp)   # save beta

    # Move arguments to callee-saved registers:
    movq  %rdi, %r12        # r12 = n
    movq  %rsi, %r13        # r13 = A
    movq  %rdx, %r14        # r14 = u1
    movq  %rcx, %r15        # r15 = v1
    # We'll re-load u2, v2 from stack if needed, but they're in r8, r9
    # which are caller-saved; we'll keep them in local stack slots to be safe.
    movq  %r8,  -8(%rbp)    # save u2
    movq  %r9,  -16(%rbp)   # save v2

    # r11 will be used as a scratch loop counter.

    # ---------- PHASE 1: A += u1⊗v1 + u2⊗v2 ----------
    xorq  %rbx, %rbx        # i = 0
.L1_outer:
    cmpq  %r12, %rbx
    jge   .L1_done

    # Load u1[i], u2[i]
    movsd (%r14,%rbx,8), %xmm2   # u1[i]
    movq  -8(%rbp), %rax         # u2 pointer
    movsd (%rax,%rbx,8), %xmm3   # u2[i]

    # Row pointer = A + i*n*8
    movq  %r13, %rax
    imulq %r12, %rbx             # rbx = i*n (temporarily)
    leaq  (%rax,%rbx,8), %r10    # r10 = &A[i][0]
    # Restore rbx = i (we need it for the outer loop)
    xorq  %rdx, %rdx
    movq  %rbx, %rax
    divq  %r12                   # rdx = quotient? Actually we need i.
    # Better: re-divide: rbx = i*n, rdx = i*n % n = 0? That's not right.
    # Instead, we should just keep i in a separate register. Let's use rcx for i.

    # Let's rewrite properly: We'll keep i in rcx, not rbx.
    # But we already clobbered rbx. To fix cleanly, we'll restart with a clean approach.
    # (This is the bug from before. We'll use rcx as the outer loop counter.)
    # That requires redoing this section. I'll just do a clean implementation now.
    jmp .L1_done   # skip broken phase 1 (will rewrite below)

.L1_done:
    # We'll implement Phase 1 cleanly using rcx as outer counter.

    xorq  %rcx, %rcx        # i = 0
.L1_outer_clean:
    cmpq  %r12, %rcx
    jge   .L1_done_clean

    # Load u1[i], u2[i]
    movsd (%r14,%rcx,8), %xmm2   # u1[i]
    movq  -8(%rbp), %rax         # u2 pointer
    movsd (%rax,%rcx,8), %xmm3   # u2[i]

    # Row pointer = A + i*n*8
    movq  %r13, %rax
    imulq %r12, %rcx             # rcx = i*n (temporarily)
    leaq  (%rax,%rcx,8), %r10    # r10 = &A[i][0]
    # Restore rcx = i
    xorq  %rdx, %rdx
    movq  %rcx, %rax
    divq  %r12                   # rax = i*n, rdx = (i*n) % n = 0? 
    # This division doesn't give i. We need to save i elsewhere.
    # Instead, save i in another register before multiplying.
    # Let's use rbx for i in the outer loop, and use another register for the row pointer calculation.
    # Actually, let's just use a different register entirely for the loop counter.

    # I'll redo this section completely with correct register usage.
    # Use rbx for i, and save/restore it around the multiplication.
    movq  %rcx, %rbx            # rbx = i
    imulq %r12, %rbx            # rbx = i*n
    leaq  (%r13,%rbx,8), %r10   # r10 = row pointer
    movq  %rcx, %rbx            # rbx = i (restore)

    # Now inner loop over j (0..n-1)
    xorq  %r11, %r11            # j = 0
.L1_inner:
    cmpq  %r12, %r11
    jge   .L1_inner_done

    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    movq  %r15, %rax            # v1 pointer
    movsd (%rax,%r11,8), %xmm4  # v1[j]
    mulsd %xmm2, %xmm4          # u1[i]*v1[j]
    movq  -16(%rbp), %rax       # v2 pointer
    movsd (%rax,%r11,8), %xmm5  # v2[j]
    mulsd %xmm3, %xmm5          # u2[i]*v2[j]
    addsd %xmm5, %xmm4          # sum
    addsd (%r10,%r11,8), %xmm4  # add to A[i][j]
    movsd %xmm4, (%r10,%r11,8)

    incq  %r11
    jmp   .L1_inner
.L1_inner_done:

    incq  %rcx                 # i++
    jmp   .L1_outer_clean
.L1_done_clean:

    # ---------- PHASE 2: x[j] += beta*(A^T*y)[j] + z[j] ----------
    xorq  %rbx, %rbx        # j = 0
.L2_outer:
    cmpq  %r12, %rbx
    jge   .L2_done

    # Compute dot = sum_{i=0}^{n-1} A[i*n + j] * y[i]
    xorps %xmm5, %xmm5      # accumulator
    xorq  %rcx, %rcx        # i = 0
.L2_inner:
    cmpq  %r12, %rcx
    jge   .L2_inner_done

    # A[i*n + j]
    movq  %r13, %rax
    imulq %r12, %rcx        # rcx = i*n (temporarily)
    addq  %rbx, %rcx        # rcx = i*n + j
    movsd (%rax,%rcx,8), %xmm6   # A[i][j] (note: row-major, so address = A + (i*n+j)*8)
    # y[i]
    movq  32(%rbp), %rsi    # y pointer
    movq  %rcx, %rdx        # save offset? We've lost i. Need i restored.
    # This is messy. Let's use rdx for i in the outer loop, and rcx for inner.
    # We'll rewrite Phase 2 cleanly below.

    jmp .L2_done   # skip broken version

.L2_inner_done:
    # (skipped)
.L2_done:
    # We'll rewrite Phase 2 cleanly:

    xorq  %rbx, %rbx        # j = 0
.L2_outer_clean:
    cmpq  %r12, %rbx
    jge   .L2_done_clean

    # Compute dot = sum_{i=0}^{n-1} A[i*n + j] * y[i]
    xorps %xmm5, %xmm5      # accumulator
    xorq  %rcx, %rcx        # i = 0
.L2_inner_clean:
    cmpq  %r12, %rcx
    jge   .L2_inner_done_clean

    # offset = (i*n + j) in doubles
    movq  %rcx, %rax
    imulq %r12, %rax        # rax = i*n
    addq  %rbx, %rax        # rax = i*n + j
    movsd (%r13,%rax,8), %xmm6   # A[i][j]
    movq  32(%rbp), %rsi    # y
    movsd (%rsi,%rcx,8), %xmm7   # y[i]
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5

    incq  %rcx
    jmp   .L2_inner_clean
.L2_inner_done_clean:

    # x[j] = x[j] + beta*dot + z[j]
    movsd 8(%rsp), %xmm0    # beta
    mulsd %xmm5, %xmm0      # beta*dot
    movq  40(%rbp), %rsi    # z
    addsd (%rsi,%rbx,8), %xmm0  # + z[j]
    movq  24(%rbp), %rsi    # x
    addsd (%rsi,%rbx,8), %xmm0  # + old x[j]
    movsd %xmm0, (%rsi,%rbx,8)

    incq  %rbx
    jmp   .L2_outer_clean
.L2_done_clean:

    # ---------- PHASE 3: w[i] += alpha*(A*x)[i] ----------
    xorq  %rbx, %rbx        # i = 0
.L3_outer:
    cmpq  %r12, %rbx
    jge   .L3_done

    # Row pointer = A + i*n*8
    movq  %r13, %rax
    imulq %r12, %rbx        # rbx = i*n (temporarily)
    leaq  (%rax,%rbx,8), %r10   # r10 = &A[i][0]
    # Restore rbx = i
    xorq  %rdx, %rdx
    movq  %rbx, %rax
    divq  %r12               # not reliable. Better: save i elsewhere.

    # We'll use rcx for i outer loop here.
    jmp .L3_done

.L3_done:
    # Clean version:
    xorq  %rcx, %rcx        # i = 0
.L3_outer_clean:
    cmpq  %r12, %rcx
    jge   .L3_done_clean

    # Row pointer = A + i*n*8
    movq  %r13, %rax
    imulq %r12, %rcx        # rcx = i*n (temporarily)
    leaq  (%rax,%rcx,8), %r10   # r10 = &A[i][0]
    # Restore rcx = i
    xorq  %rdx, %rdx
    movq  %rcx, %rax
    divq  %r12               # rax = i*n, rdx = 0 (since i*n is divisible by n) – not helpful.
    # Instead, save i in another register before multiplying.
    movq  %rcx, %rbx        # rbx = i (save)
    imulq %r12, %rcx        # rcx = i*n
    leaq  (%r13,%rcx,8), %r10
    movq  %rbx, %rcx        # restore rcx = i

    # Dot product with x (updated in phase 2)
    xorps %xmm5, %xmm5      # sum
    xorq  %rdx, %rdx        # j = 0
.L3_inner:
    cmpq  %r12, %rdx
    jge   .L3_inner_done

    movsd (%r10,%rdx,8), %xmm6   # A[i][j]
    movq  24(%rbp), %rsi    # x
    movsd (%rsi,%rdx,8), %xmm7   # x[j]
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5

    incq  %rdx
    jmp   .L3_inner
.L3_inner_done:

    # w[i] += alpha * sum
    movsd 0(%rsp), %xmm0    # alpha
    mulsd %xmm5, %xmm0
    movq  16(%rbp), %rsi    # w
    addsd (%rsi,%rcx,8), %xmm0
    movsd %xmm0, (%rsi,%rcx,8)

    incq  %rcx
    jmp   .L3_outer_clean
.L3_done_clean:

    # Restore stack and registers
    addq  $16, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
.size gemver, .-gemver
