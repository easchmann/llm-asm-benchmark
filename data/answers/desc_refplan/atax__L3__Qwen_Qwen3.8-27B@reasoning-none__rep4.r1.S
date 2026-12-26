    .text
    .globl atax
    .type atax, @function

atax:
    # System V calling convention:
    #   m   = rdi
    #   n   = rsi
    #   A   = rdx
    #   x   = rcx
    #   y   = r8
    #   tmp = r9
    #
    # Compute y = A^T * (A * x)
    # We'll use tmp to store A*x first, then compute A^T*tmp into y.
    #
    # We can only use caller-saved registers without saving callee-saved ones.
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11
    # We need to be careful about preserving values.
    #
    # Strategy:
    # 1. Save the arguments we need repeatedly to safe registers.
    #    But we only have r8-r11 as extra caller-saved.
    #    rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    #    We can use r10, r11 for loops/counters.
    #
    # Let me restructure:
    # - r10 = m (loop counter for rows)
    # - r11 = n (loop counter for columns)
    # - rdx = A pointer (we'll advance it)
    # - rcx = x pointer
    # - r8  = y pointer
    # - r9  = tmp pointer
    # - rdi = will be used as row index i (0 to m-1)
    # - rsi = will be used as column index j (0 to n-1)
    #
    # Actually, let's think about this more carefully.
    # We need:
    #   For each row i (0..m-1):
    #     tmp[i] = sum_j A[i*n+j] * x[j]
    #   For each column j (0..n-1):
    #     y[j] = sum_i A[i*n+j] * tmp[i]
    #
    # In the second loop, we need A again, so we need to reset the A pointer.
    #
    # Let me save the base addresses:
    # We'll use r10 and r11 for counts, and keep the base pointers in the original regs.
    #
    # Plan:
    # 1. Save m to r10, n to r11
    # 2. Compute tmp = A * x
    #    - Use rdx as current row pointer (A + i*n*8)
    #    - Use rcx as x pointer
    #    - rdi = i (row index, 0 to m-1)
    #    - rsi = j (col index, 0 to n-1)
    # 3. Compute y = A^T * tmp
    #    - Reset rdx to A base
    #    - Use r8 as y pointer
    #    - Use r9 as tmp pointer
    #    - rsi = j (col index, 0 to n-1)
    #    - rdi = i (row index, 0 to m-1)

    mov     r10, rdi          # r10 = m
    mov     r11, rsi          # r11 = n

    # Phase 1: tmp[i] = dot product of A[i,*] and x
    # rdx = A, rcx = x, r9 = tmp
    # rdi = row index i, rsi = col index j

    test    r10, r10
    jle     .Lphase2

    xor     rdi, rdi          # i = 0
.Lrow_loop:
    # Compute dot product for row i
    # sum = 0
    vxorpd  xmm0, xmm0, xmm0
    xor     rsi, rsi          # j = 0

    # Row base address: rdx + i*n*8
    # We'll compute this by advancing rdx each iteration
    # Actually, let's compute the row base using lea
    # row_base = rdx_base + i * n * 8
    # But we need the original rdx. Let me save it.
    # Actually, let me just use a separate pointer that advances by n*8 each row.

    # Let me use a different approach: keep a running pointer to the current row.
    # At the start of each row i, the row pointer should be A + i*n*8.
    # I'll advance it by n*8 after processing each row.

    # For now, let me compute the row base on the fly.
    # Since n*8 can be large, let's use:
    #   lea row_ptr, [rdx + rdi * r11 * 8]  -- but this is complex in AT&T

    # Simpler: use a running pointer
    # Let me save the base A pointer in r12... but r12 is callee-saved.
    # I need to save/restore it.

    # Alternative: just do the math each time.
    # offset = i * n * 8 + j * 8
    # We can compute: rsi = j, and the row base = original_A + rdi * r11 * 8

    # Let me save original A to r13 (callee-saved, must save/restore)
    push    r12
    push    r13
    push    r14

    mov     r12, rdx          # r12 = base of A
    mov     r13, rcx          # r13 = base of x
    mov     r14, r9           # r14 = base of tmp

    # Now use rdx as running row pointer
    mov     rdx, r12          # rdx = current row base = A + 0

.Lrow_loop2:
    # rdx points to current row
    # Compute sum = 0
    vxorpd  xmm0, xmm0, xmm0
    xor     rsi, rsi          # j = 0

.Ldot_inner:
    # Load A[i*n + j] from rdx + j*8
    # Load x[j] from r13 + j*8
    vmovsd  xmm1, (rdx, rsi, 8)
    vmovsd  xmm2, (r13, rsi, 8)
    vmulsd  xmm1, xmm1, xmm2
    vaddsd  xmm0, xmm0, xmm1

    inc     rsi
    cmp     rsi, r11
    jb      .Ldot_inner

    # Store sum to tmp[i] = r14 + i*8
    vmovsd  (r14, rdi, 8), xmm0

    # Advance to next row
    # rdx += n * 8
    lea     rdx, [rdx + r11, 8]
    # Wait, that's wrong. We need rdx = rdx + r11 * 8
    # Use: mov rax, r11; shl rax, 3; add rdx, rax

    mov     rax, r11
    shl     rax, 3            # rax = n * 8
    add     rdx, rax

    inc     rdi
    cmp     rdi, r10
    jb      .Lrow_loop2

    # Phase 2: y[j] = sum_i A[i*n + j] * tmp[i]
    # Reset rdx to A base
    mov     rdx, r12          # rdx = A base

    xor     rsi, rsi          # j = 0

.Lcol_loop:
    # For column j, compute sum over i of A[i*n + j] * tmp[i]
    # A[i*n + j] is at A + i*n + j, so byte offset = (i*n + j) * 8
    # = i*n*8 + j*8
    # We can iterate i from 0 to m-1
    vxorpd  xmm0, xmm0, xmm0
    xor     rdi, rdi          # i = 0

    # Precompute j*8
    mov     rax, rsi
    shl     rax, 3            # rax = j * 8

.Ltranspose_inner:
    # A[i*n + j] at address: r12 + i*n*8 + j*8
    # tmp[i] at address: r14 + i*8
    #
    # For A[i*n + j]: offset = i * (n*8) + j*8
    # We can use: lea with scaled index, but it's complex.
    # Let's compute: i * n * 8 + j * 8

    # We can maintain a running pointer for the A element too.
    # Start at r12 + j*8, then add n*8 each iteration.

    # Let me use a separate pointer for A column access
    # At i=0: A[j] is at r12 + j*8
    # At i=1: A[n+j] is at r12 + n*8 + j*8
    # etc.

    # I'll use rdx as the running pointer for A column elements
    # But rdx is currently r12 (base). Let me use a different reg.

    # Actually, let me just compute the offset each time.
    # offset_A = rdi * r11 * 8 + rsi * 8
    # = (rdi * r11 + rsi) * 8

    mov     rax, rdi
    mul     rax, r11          # rax = i * n
    add     rax, rsi          # rax = i*n + j
    shl     rax, 3            # rax = (i*n + j) * 8

    vmovsd  xmm1, (r12, rax)
    vmovsd  xmm2, (r14, rdi, 8)
    vmulsd  xmm1, xmm1, xmm2
    vaddsd  xmm0, xmm0, xmm1

    inc     rdi
    cmp     rdi, r10
    jb      .Ltranspose_inner

    # y[j] was zeroed? No, we didn't zero y. The problem says y is output only.
    # Wait, re-reading: "y is output only and its initial contents are undefined."
    # So we just store, not accumulate. But we're computing the full sum, so store is fine.
    vmovsd  (r8, rsi, 8), xmm0

    inc     rsi
    cmp     rsi, r11
    jb      .Lcol_loop

    # Cleanup
    pop     r14
    pop     r13
    pop     r12

    vzeroupper
    ret

    .section .note.GNU-stack, "", @progbits
