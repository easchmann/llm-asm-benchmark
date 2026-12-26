    .text
    .globl mvt
    .type mvt, @function

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

    # Compute rax = n & -4  (number of columns for SIMD)
    movq %rdi, %rax
    andq $-4, %rax

    # Row index i in r10
    xorl %r10d, %r10d          # i = 0

.row_loop:
    cmpq %rdi, %r10
    jge .done

    # Broadcast y_2[i] into ymm3
    vbroadcastsd (%r8,%r10,8), %ymm3

    # Clear ymm2 for dot product
    vxorpd %ymm2, %ymm2, %ymm2

    # Current row pointer in r11 = A + i*n  (we'll keep row base in r9, row pointer in r11)
    movq %r9, %r11             # r11 = start of row i

    # Column index j in r12? No — use rbx? No, use r11 offset with r12? No, we'll use caller-saved rbx? rbx is callee-saved too.
    # Use r11 as row pointer, and use r12 is forbidden; we'll use rcx which is caller-saved but we need it for y_1.
    # Better: use r14? Also callee-saved. Use rdx? We need it for x2. Use rsi? We need it for x1.
    # We have r9 = A, rdi = n, r8 = y_2, rcx = y_1, rdx = x2, rsi = x1.
    # Only r10, r11, rax, rbx (callee-saved), r12-r15 (callee-saved) are free except rsp/rbp.
    # Wait, rbx is callee-saved too.
    # We can use r11 as a column counter and recompute row pointer each time or use r11 for row pointer and r10 for row loop, but r11 is caller-saved.
    # Let's use r11 as column counter j, and compute row pointer from r9 + i*n each iteration.
    # But we need row pointer in SIMD addressing; we can just use r9 as base and compute offset r9 + (i*n + j)*8 in addressing mode.
    # Actually easier: keep r11 = j, and address A[i][j] as (%r9, %r10, 8) with n scaling? Not possible in one instruction.
    # We'll recompute row pointer each row into r11, then use (r11, r12, 8) with r12 as j. That's fine but r12 is callee-saved.
    # We can avoid r12 by using rcx as j temporarily? But we need rcx for y_1.
    # Let's save r12 and r13 at the start, then use them freely.
    # But previous error was that I didn't save r12. So save r12, r13, r14, r15? Only need r12? Actually we need r12 for j, and maybe r13 for nothing.
    # Let's push r12 and r13 at the start.

    pushq %r12
    pushq %r13
    # now we can use r12, r13 freely.

    # Actually, it's cleaner to just push and pop around whole function. Let's do that.

    # Save callee-saved registers we use: r12, r13 (maybe r14 too)
    # We'll also use r15? Not needed.

    # Let's restructure: start by pushing r12, r13, r14, r15 (all we use)  

    # Actually, we only need r12 for the column counter and r13 for maybe something else? Not needed.
    # We can use r12 for j, and r11 for row pointer.
    # We'll push r12 at function start, pop at end.

    # Let's rewrite: at entry push r12, then do everything, pop r12, ret.

    # But we already have code that uses r12 without saving. So fix by adding push/pop.

    # Here's the proper fix: at the very beginning, push r12, and before ret, pop r12.

    # Also we don't need rbp, so remove that.

    # Let's provide the corrected code:

    # (just use r12 as column counter, and save/restore it)

    # Instead of rewriting everything, I'll present the final corrected file.

    .text
    .globl mvt
    .type mvt, @function

mvt:
    pushq %r12                # save callee-saved r12
    # rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A

    movq %rdi, %rax
    andq $-4, %rax            # rax = n & -4

    xorl %r10d, %r10d         # i = 0

.row_loop:
    cmpq %rdi, %r10
    jge .done

    vbroadcastsd (%r8,%r10,8), %ymm3
    vxorpd %ymm2, %ymm2, %ymm2

    movq %r9, %r11            # r11 = pointer to row i
    xorl %r12d, %r12d         # j = 0

.cmp_vec:
    cmpq %rax, %r12
    jge .scalar_loop

    vmovupd (%r11,%r12,8), %ymm4          # A[i][j..j+3]
    vmovupd (%rcx,%r12,8), %ymm5          # y_1[j..j+3]
    vmulpd %ymm5, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2            # dot sum

    vmovupd (%rdx,%r12,8), %ymm5          # x2[j..j+3]
    vmulpd %ymm3, %ymm4, %ymm4            # A * y_2[i]
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%r12,8)          # store

    addq $4, %r12
    jmp .cmp_vec

.scalar_loop:
    cmpq %rdi, %r12
    jge .finish_row

    movsd (%r11,%r12,8), %xmm4            # A[i][j]
    movsd (%rcx,%r12,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2                    # scalar sum low lane

    movsd (%rdx,%r12,8), %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, (%rdx,%r12,8)

    incq %r12
    jmp .scalar_loop

.finish_row:
    # reduce ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vperm2f128 $1, %ymm2, %ymm2, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm0         # sum in xmm0 low

    addsd (%rsi,%r10,8), %xmm0
    movsd %xmm0, (%rsi,%r10,8)

    leaq (%r9,%rdi,8), %r9                # r9 += n*8
    incq %r10
    jmp .row_loop

.done:
    vzeroupper
    popq %r12
    ret
    .size mvt, .-mvt
