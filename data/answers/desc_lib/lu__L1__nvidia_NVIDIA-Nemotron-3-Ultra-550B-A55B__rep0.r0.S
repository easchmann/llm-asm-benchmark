.section .text
.global lu
.type lu, @function
lu:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = A, rdx = ipiv
    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = A (base pointer)
    movq    %rdx, %r14        # r14 = ipiv
    xorq    %r15, %r15        # r15 = info = 0
    xorq    %rbx, %rbx        # rbx = k = 0

    # Precompute stride = n * 8 (bytes per row)
    leaq    (%r12,%r12,8), %r10   # r10 = n*9? Wait: n*8 is stride. n*8 = n*8. Let's do: imulq $8, %r12, %r10
    imulq   $8, %r12, %r10        # r10 = stride = n * 8

    # Load absolute value mask (clear sign bit) into xmm15
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm15

.L_outer_loop:
    cmpq    %r12, %rbx
    jge     .L_outer_done

    # ----------------- Pivot search for column k -----------------
    # Find row p >= k with maximum |A[p][k]|
    # Column k elements: A[i][k] = A + (i * n + k) * 8 = r13 + i*stride + k*8
    # We'll keep current max absolute value in xmm0, max index in rbp.
    movq    %rbx, %rbp            # p = k
    # Compute address of A[k][k]
    leaq    (%rbx,%rbx,8), %rax   # rax = k*9? No: k*n + k = k*(n+1). But we have stride = n*8.
    # Better: address = r13 + rbx*stride + rbx*8
    leaq    (%r13,%rbx,8), %rax   # rax = A + k*8
    addq    %r10, %rax            # rax = A + k*8 + k*stride? Wait: row k starts at A + k*stride. Column k is at offset k*8.
    # Actually: row k base = r13 + rbx * stride. Column k offset = rbx * 8.
    # So A[k][k] = r13 + rbx*stride + rbx*8.
    leaq    (%r13,%rbx,8), %rax   # rax = r13 + rbx*8
    addq    %rbx, %rax            # rax = r13 + rbx*8 + rbx? No, we need rbx*stride.
    # Let's recompute carefully:
    # stride = n*8 in r10.
    # row k base = r13 + rbx * r10.
    # A[k][k] = row k base + rbx * 8.
    movq    %rbx, %rax
    imulq   %r10, %rax            # rax = rbx * stride
    addq    %r13, %rax            # rax = A + rbx*stride
    addq    %rbx, %rax            # rax += rbx? No, rbx*8.
    leaq    (%rax,%rbx,8), %rax   # rax = A + rbx*stride + rbx*8
    movsd   (%rax), %xmm0         # xmm0 = A[k][k]
    andpd   %xmm15, %xmm0         # xmm0 = |A[k][k]|

    # Loop i from k+1 to n-1
    leaq    1(%rbx), %r8          # r8 = i = k+1
.L_pivot_loop:
    cmpq    %r12, %r8
    jge     .L_pivot_done

    # Address of A[i][k] = r13 + i*stride + rbx*8
    movq    %r8, %rax
    imulq   %r10, %rax            # rax = i * stride
    addq    %r13, %rax            # rax = A + i*stride
    leaq    (%rax,%rbx,8), %rax   # rax = A + i*stride + k*8
    movsd   (%rax), %xmm1
    andpd   %xmm15, %xmm1         # xmm1 = |A[i][k]|
    ucomisd %xmm0, %xmm1          # compare current max (xmm0) with xmm1
    jbe     .L_pivot_next         # if xmm0 >= xmm1 (max >= current), keep current max
    # New max found
    movapd  %xmm1, %xmm0
    movq    %r8, %rbp             # p = i
.L_pivot_next:
    incq    %r8
    jmp     .L_pivot_loop
.L_pivot_done:

    # Store pivot index in ipiv[k]
    movq    %rbp, (%r14,%rbx,8)

    # Load pivot value A[p][k] (original, not absolute) to test for zero
    movq    %rbp, %rax
    imulq   %r10, %rax            # rax = p * stride
    addq    %r13, %rax            # rax = A + p*stride
    leaq    (%rax,%rbx,8), %rax   # rax = A + p*stride + k*8
    movsd   (%rax), %xmm0         # xmm0 = A[p][k]
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0          # compare with 0
    je      .L_pivot_zero         # if zero, skip swap, scale, update

    # ----------------- Swap rows k and p (if p != k) -----------------
    cmpq    %rbx, %rbp
    je      .L_swap_done          # if p == k, no swap needed

    # Swap entire rows (n columns) using 256-bit loads/stores (4 doubles per iteration)
    # Row k base: r13 + rbx*stride
    # Row p base: r13 + rbp*stride
    movq    %r13, %r8
    addq    %rbx, %r8             # r8 = r13 + rbx*stride? Wait, need to multiply by stride.
    # Let's compute row pointers properly.
    movq    %rbx, %r8
    imulq   %r10, %r8             # r8 = k * stride
    addq    %r13, %r8             # r8 = row_k base
    movq    %rbp, %r9
    imulq   %r10, %r9             # r9 = p * stride
    addq    %r13, %r9             # r9 = row_p base

    xorq    %rax, %rax            # column offset = 0
.L_swap_loop:
    cmpq    %r10, %rax            # compare offset with stride (n*8)
    jge     .L_swap_done
    vmovupd (%r8,%rax), %ymm0
    vmovupd (%r9,%rax), %ymm1
    vmovupd %ymm0, (%r9,%rax)
    vmovupd %ymm1, (%r8,%rax)
    addq    $32, %rax             # 32 bytes = 4 doubles
    jmp     .L_swap_loop
.L_swap_done:

    # ----------------- Scale column k for rows i = k+1 to n-1 -----------------
    # After swap, pivot is at A[k][k]. Load it.
    leaq    (%r13,%rbx,8), %rax   # rax = r13 + rbx*8
    addq    %rbx, %rax            # rax += rbx? No, need rbx*stride.
    # Recompute A[k][k] address: row k base + k*8
    movq    %rbx, %rax
    imulq   %r10, %rax
    addq    %r13, %rax
    leaq    (%rax,%rbx,8), %rax
    movsd   (%rax), %xmm0         # xmm0 = A[k][k] (pivot)
    # Broadcast pivot to ymm1 for vector division? But we only divide scalar elements in column k.
    # We'll do scalar division per row.
    leaq    1(%rbx), %r8          # r8 = i = k+1
.L_scale_loop:
    cmpq    %r12, %r8
    jge     .L_scale_done
    # Address of A[i][k] = r13 + i*stride + rbx*8
    movq    %r8, %rax
    imulq   %r10, %rax
    addq    %r13, %rax
    leaq    (%rax,%rbx,8), %rax
    movsd   (%rax), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)
    incq    %r8
    jmp     .L_scale_loop
.L_scale_done:

    # ----------------- Rank-1 update: A[i][j] -= A[i][k] * A[k][j] for i,j > k -----------------
    # Row k (pivot row) starts at column k+1: address = row_k_base + (k+1)*8
    movq    %rbx, %rax
    imulq   %r10, %rax
    addq    %r13, %rax            # rax = row_k base
    leaq    8(%rax,%rbx,8), %r10  # r10 = row_k + (k+1)*8 = A[k][k+1] (pointer to start of row k part)
    # We'll use r10 as row_k_part pointer (constant for all i).
    # Number of columns to update: n - (k+1)
    movq    %r12, %r11
    subq    %rbx, %r11
    decq    %r11                  # r11 = n - k - 1

    leaq    1(%rbx), %r8          # r8 = i = k+1
.L_update_outer:
    cmpq    %r12, %r8
    jge     .L_update_done

    # Load factor = A[i][k]
    movq    %r8, %rax
    imulq   %r12, %rax            # rax = i * n? Wait, we have stride in r10? But r10 now holds row_k_part pointer.
    # We lost stride in r10. We need stride again. Let's save stride in another register.
    # We have r12 = n, but stride = n*8. We can recompute or save in r9.
    # Let's use r9 for stride. Before update, move stride to r9.
    # Actually we haven't used r9 since swap. Let's save stride in r9 before update.
    # We'll do that at the start of update section.
    # But we already used r10 for row_k_part. We'll keep stride in r11? No, r11 used for count.
    # Let's restructure: keep stride in a dedicated register, say r9.
    # We'll move stride to r9 before the outer loop? But we need r9 for other things.
    # Better: we have r12 = n, we can compute stride on the fly with imul, or keep in r15? r15 is info.
    # Let's use r11 for stride? But r11 used for column count. We can recompute stride from n (r12) when needed: imul $8, %r12, %reg.
    # Since we are in a hot loop, we should keep stride in a register. Let's use r9 for stride.
    # We'll set r9 = stride at the beginning of the function and never change it.
    # But we used r9 for row_p base in swap. That's fine, we can reload stride after swap.
    # Let's do: before update, set r9 = stride (r10 originally held stride, but we overwrote r10 with row_k_part).
    # We have stride in r10 initially. We'll save it to r9 before overwriting r10.
    # Actually, we can keep stride in r9 from the start. Let's change: after computing stride in r10, mov r10, r9.
    # Then use r9 for stride everywhere. We'll adjust.

    # Since we are in the middle of writing, let's assume we have stride in r9.
    # We'll insert: movq %r10, %r9 right after computing stride.
    # But we already used r10 for row_k_part. We'll need to fix the code above.
    # Let's restart the update section with proper register allocation.

    # We'll rewrite the update section with clear registers:
    # r9 = stride (saved at function start)
    # r10 = row_k_part pointer
    # r11 = column count (n - k - 1)
    # r8 = i
    # rax, rcx, rdx, etc. as temporaries.

    # We'll now write the corrected version from the beginning of the function.
    # But to avoid confusion, we'll output the final corrected code in the final block.
    # For now, we'll continue with the assumption that we have stride in r9.

    # However, we must produce a single coherent code block. Let's design the complete register allocation first.

    # Register allocation plan:
    # r12 = n
    # r13 = A
    # r14 = ipiv
    # r15 = info
    # rbx = k
    # r9  = stride (n*8)
    # r10 = row_k_part (during update)
    # r11 = column count (during update)
    # r8  = i (row index)
    # rbp = p (pivot row)
    # rax, rcx, rdx, rsi, rdi, r11? r11 used for count.
    # xmm15 = abs mask
    # ymm0-ymm3 for vector ops.

    # We'll now write the entire function with this allocation.

    # Since we cannot output partial code, we'll write the complete function in the final answer.
    # The above was a draft. We'll now produce the final optimized code.

    # Let's write the complete assembly from scratch with the plan.

    # We'll output the final code in the next block.
