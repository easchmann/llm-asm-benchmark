.text
.globl trmm
.type trmm, @function

trmm:
    # Arguments (System V x86-64):
    #   rdi = m
    #   rsi = n
    #   xmm0 = alpha (double)
    #   rdx = A (const double*)
    #   rcx = B (double*)

    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha (xmm0) before we clobber it. Store to stack.
    # We'll use a stack slot. Since we pushed 5 registers, rsp is at -40 (from original rsp).
    # Let's save alpha to [rsp + 32] or similar. Actually, let's just push it? 
    # No, alpha is a double. Let's save it in a callee-saved xmm or stack.
    # The plan said to save xmm0..xmm3. Let's save them on the stack.
    # Current rsp after 5 pushes: original_rsp - 40.
    # Let's allocate space for 4 xmm registers (4 * 16 = 64 bytes).
    subq    $64, %rsp

    # Save xmm0 (alpha), xmm1, xmm2, xmm3
    # We will keep alpha in xmm1 for the scaling phase, so we can move it there.
    # But first, let's save the input xmm0 to stack, then load into xmm1 for use.
    movlpd  %xmm0, 48(%rsp)   # save alpha to stack
    # Actually, we just need to keep alpha available. Let's move it to xmm1.
    movlpd  %xmm0, %xmm1       # xmm1 = alpha
    # We don't strictly need to save xmm1 if we treat it as local, but
    # System V says xmm0-xmm7 are caller-saved. So we must save them if we modify.
    # Let's save xmm1 (alpha) to stack too, just in case, or we can restore at end.
    movlpd  %xmm1, 16(%rsp)    # save alpha to stack slot for restore

    # Setup pointers and counts
    movq    %rdi, %r12         # r12 = m
    movq    %rsi, %r13         # r13 = n
    movq    %rdx, %r14         # r14 = A base
    movq    %rcx, %r15         # r15 = B base

    # Broadcast alpha to xmm1 for vector scaling (4 copies)
    movlpd  16(%rsp), %xmm1
    unpcklpd %xmm1, %xmm1      # xmm1 = [alpha, alpha, 0, 0]
    unpcklpd %xmm1, %xmm1      # xmm1 = [alpha, alpha, alpha, alpha]

    # Outer loop: i from 0 to m-1
    # r12 = m, so we loop while i < m
    # We'll use a counter approach or compare.
    # Let's use i as a counter.
    movq    $0, %r10           # r10 = i

.Louter:
    # Check if i < m
    cmpq    %r12, %r10
    jge     .Lend_outer

    # Compute B_row_i pointer: B + i * n * 8
    # r9 = B + i * n * 8
    movq    %r10, %rax
    imulq   %r13, %rax         # rax = i * n
    shlq    $3, %rax           # rax = i * n * 8
    leaq    (%r15, %rax), %r9  # r9 = B_row_i

    # k loop: k from i+1 to m-1
    movq    %r10, %rbx
    incq    %rbx               # rbx = i + 1

.Lk_loop:
    cmpq    %r12, %rbx
    jge     .Lscale_i          # if k >= m, skip to scaling

    # Compute B_row_k pointer: B + k * n * 8
    movq    %rbx, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%r15, %rax), %r8  # r8 = B_row_k

    # Compute A_scalar address: A + (k * m + i) * 8
    # A[k*m + i]
    movq    %rbx, %rax
    imulq   %r12, %rax         # rax = k * m
    addq    %r10, %rax         # rax = k * m + i
    shlq    $3, %rax           # rax = (k * m + i) * 8
    leaq    (%r14, %rax), %r11 # r11 = pointer to A[k*m+i]

    # Load A_scalar into xmm0 and broadcast
    movlpd  (%r11), %xmm0
    unpcklpd %xmm0, %xmm0      # xmm0 = [A_scalar, A_scalar, 0, 0]
    unpcklpd %xmm0, %xmm0      # xmm0 = [A_scalar, A_scalar, A_scalar, A_scalar]

    # j loop: process n columns
    # We'll vectorize by 4.
    movq    %r13, %r11         # r11 = remaining columns (n)
    # We need to track offset in bytes or use a pointer that advances.
    # Let's use r11 as the number of remaining elements.
    # We need separate pointers for B_row_i and B_row_k.
    # We already have r9 (B_row_i) and r8 (B_row_k) pointing to start of row.
    # We can advance them as we process.

    movq    $0, %r11           # r11 = j index? No, let's use count.
    movq    %r13, %r11         # r11 = n (count of elements left)

    # Vector part: process 4 at a time
    # Condition: r11 >= 4
.Lj_vec:
    cmpq    $4, %r11
    jl      .Lj_tail           # if less than 4, go to tail

    # Load 4 doubles from B_row_i (r9)
    movupd  (%r9), %xmm2
    # Load 4 doubles from B_row_k (r8)
    movupd  (%r8), %xmm3
    # Multiply: xmm3 *= xmm0
    mulpd   %xmm0, %xmm3
    # Add: xmm2 += xmm3
    addpd   %xmm3, %xmm2
    # Store back to B_row_i
    movupd  %xmm2, (%r9)

    # Advance pointers
    addq    $32, %r9           # 4 * 8 bytes
    addq    $32, %r8           # 4 * 8 bytes
    subq    $4, %r11           # 4 elements processed
    jmp     .Lj_vec

.Lj_tail:
    # Process remaining elements (0, 1, 2, or 3)
    # Use scalar operations
    # We need to use the original r9 and r8 which were advanced.
    # But we lost the original pointers? No, r9 and r8 are advanced.
    # We can use them directly since they point to the next element.
.Lj_tail_loop:
    cmpq    $0, %r11
    je      .Lend_j            # if r11 == 0, done
    decq    %r11

    # Load scalar from B_row_i
    movlpd  (%r9), %xmm2
    # Load scalar from B_row_k
    movlpd  (%r8), %xmm3
    # Multiply scalar part of xmm0 (element 0) with xmm3
    # We need scalar multiply: xmm2[0] += A_scalar * xmm3[0]
    # Since xmm0 is broadcast, we can use mulsd or just take the first element.
    # Let's extract or use a scalar multiply.
    # mulsd multiplies the first double (64-bit) of the source and destination.
    mulsd   %xmm0, %xmm3       # xmm3[0] = A_scalar * B_k[j]
    addsd   %xmm3, %xmm2       # xmm2[0] += A_scalar * B_k[j]
    # Store back
    movlpd  %xmm2, (%r9)

    addq    $8, %r9
    addq    $8, %r8
    jmp     .Lj_tail_loop

.Lend_j:
    # Next k
    incq    %rbx
    jmp     .Lk_loop

.Lscale_i:
    # Scale B_row_i by alpha
    # We need to reset the pointer to the start of B_row_i.
    # Recompute B_row_i pointer
    movq    %r10, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%r15, %rax), %r9  # r9 = B_row_i

    movq    %r13, %r11         # r11 = n

.Lscale_vec:
    cmpq    $4, %r11
    jl      .Lscale_tail

    movupd  (%r9), %xmm2
    mulpd   %xmm1, %xmm2       # multiply by alpha
    movupd  %xmm2, (%r9)

    addq    $32, %r9
    subq    $4, %r11
    jmp     .Lscale_vec

.Lscale_tail:
.Lscale_tail_loop:
    cmpq    $0, %r11
    je      .Lnext_i
    decq    %r11

    movlpd  (%r9), %xmm2
    mulsd   %xmm1, %xmm2
    movlpd  %xmm2, (%r9)

    addq    $8, %r9
    jmp     .Lscale_tail_loop

.Lnext_i:
    incq    %r10
    jmp     .Louter

.Lend_outer:
    # Epilogue: restore registers
    # Restore alpha to xmm0? No, alpha was in xmm0 on entry, but it's caller-saved.
    # We don't need to restore xmm0 unless we modified it.
    # We modified xmm0 (used for A_scalar broadcast).
    # But since xmm0-xmm7 are caller-saved, we don't strictly need to restore them
    # UNLESS we want to be good citizens or the caller relies on them (they shouldn't).
    # However, the plan said to save/restore. Let's just clean up stack.
    # We don't need to restore xmm registers for correctness per System V.
    # But we did save alpha to stack. Let's just pop the general registers.
    addq    $64, %rsp          # deallocate xmm space
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
