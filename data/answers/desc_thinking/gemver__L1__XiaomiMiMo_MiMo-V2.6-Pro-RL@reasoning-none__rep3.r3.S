.globl gemver

.text
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save floating-point arguments before clobbering xmm0/xmm1
    subq    $24, %rsp
    vmovsd  %xmm0, 0(%rsp)        # alpha
    vmovsd  %xmm1, 8(%rsp)        # beta

    # Register usage:
    #   %rdi = n
    #   %rsi = A (const pointer, not modified)
    #   %rdx = u1
    #   %rcx = v1
    #   %r8  = u2
    #   %r9  = v2
    #   %r10 = y  (stack arg 32(%rsp) after pushq's and subq, see below)
    #   %r11 = z  (stack arg 40(%rsp))
    #   %rbx = w  (stack arg 16(%rsp))
    #   %r15 = x  (stack arg 24(%rsp))

    # After 5 pushq's and subq $24:
    #   original rsp at entry = R
    #   stack at current rsp = R - 40 - 24 = R - 64
    #   w  = 8 pushes? let's compute: stack args at entry:
    #     8(%rsp_entry)  = w
    #     16(%rsp_entry) = x
    #     24(%rsp_entry) = y
    #     32(%rsp_entry) = z
    #   We did 5 pushes (40 bytes) + sub 24 = 64 bytes total.
    #   So current rsp + 64 = rsp_entry, thus:
    #     w  = 64 + 8  = 72(%rsp)
    #     x  = 64 + 16 = 80(%rsp)
    #     y  = 64 + 24 = 88(%rsp)
    #     z  = 64 + 32 = 96(%rsp)

    movq    72(%rsp), %rbx        # w
    movq    80(%rsp), %r15        # x
    movq    88(%rsp), %r10        # y
    movq    96(%rsp), %r11        # z

    movq    %rdi, %r12            # r12 = n (saved, won't clobber)

    # ================================================================
    # Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ================================================================
    # For each row i:
    #   outer = u1[i]; outer2 = u2[i];
    #   for each j: A[i][j] += outer*v1[j] + outer2*v2[j]
    #
    # Vectorized: broadcast outer into ymm, then for 4 j's at once:
    #   %ymm6 = u1[i] broadcast (4 doubles)
    #   %ymm7 = u2[i] broadcast (4 doubles)
    #   %ymm3 = v1[j..j+3]
    #   %ymm4 = v2[j..j+3]
    #   %ymm2 = A[i][j..j+3]
    #   result = ymm2 + ymm6*ymm3 + ymm7*ymm4 (fused multiply-add)

    # Outer loop over i
    movq    %r12, %r13            # i counter
    xorq    %r14, %r14            # i*8 offset into u1/u2 (byte)

.L_loop1:
    testq   %r13, %r13
    jz      .L_loop1_done

    # Row base pointer: rows are n doubles apart
    # Current row pointer = %rsi + (i*8 * n)... let's compute per row.
    # Actually let's just use a separate row pointer.

    # Broadcast u1[i], u2[i]
    vmovsd  (%rdx, %r14), %xmm6
    vbroadcastsd %xmm6, %ymm6
    vmovsd  (%r8, %r14), %xmm7
    vbroadcastsd %xmm7, %ymm7

    # Compute row start pointer for row i
    # We need A_base + i * n * 8
    # Track cumulative offset in %r13? No, %r13 is i counter.
    # Let's use a separate register for row pointer.

    # Actually, let's override loop1 with a different register plan:
    # %r13 = i counter going down
    # %r14 = u1/u2 offset (i*8)
    # %rbx... we can't clobber rbx (w).
    # Let's use stack slot to keep row pointer.

    # Simplify: recompute row base each time from scratch
    # row_base = A + (n - r13) * n * 8 ... messy.
    #
    # Better: keep a "row pointer" register. Let's use %r12 as loop1 row ptr,
    # and keep n in stack. Hmm, we need n later too.
    #
    # Simplest: rename so that:
    #   %r12 = n (kept throughout)
    #   For loop1, maintain row pointer in a stack slot or use rbp.
    #
    # Actually, let's just push the row pointer onto the stack temporarily.
    # Or: compute row ptr = A + i*n*8 where i is computed as n - r13 + something.
    # We track i by r14 = i*8, so i = r14/8, row_offset = i * n * 8 = r14 * n.
    # So row_ptr = A + r14 * n. We can do this with lea after imul, but imul is slow.
    #
    # Better: track a per-row pointer that advances by n*8 per row. Use %rbp as scratch.

    # Track row_base in %rbp (callee-saved, but we don't strictly need it as callee-saved
    # since we restore %rbp ourselves — but %rbp could be the frame pointer...
    # For x86-64 Linux, %rbp is callee-saved. We need to preserve it. Let's push it.

    # Actually, let's just restructure to avoid all this: iterate i forward,
    # keeping row pointer in %rbp (pushed/restored at prologue).

    # Let's restart register allocation cleanly:
    #   rdi = n (we'll copy to r12)
    #   rsi = A base (fixed)
    #   rdx = u1 base (fixed)
    #   rcx = v1 base (fixed)
    #   r8  = u2 base (fixed)
    #   r9  = v2 base (fixed)
    #   r10 = y base (fixed)
    #   r11 = z base (fixed)
    #   rbx = w base (fixed)
    #   r15 = x base (fixed)
    #   r12 = n (fixed)
    #   r13 = scratch (loop var)
    #   r14 = scratch (loop var, byte offsets)
    #   rbp = scratch (row pointer)

    # Push %rbp at prologue. But we already don't use frame pointer.
    # We didn't push %rbp in current prologue. Let's add it... but stack layout
    # calculations would shift. Let's just avoid %rbp and use it carefully
    # with push/pop around each section.

    # Alternative cleanest approach: precompute row_ptr increments.

    # ------- Restart loop 1 approach -------
    # We'll iterate i from 0 to n-1 forward.
    # Row pointer is incremented by n*8 each iteration. Use %rbp as row ptr —
    # but we need to save/restore %rbp. Let's push it now (before we read stack args).

    # Actually, we need to re-do the prologue. Let's just hold row ptr in stack slot
    # at 0-8(%rsp) (since alpha/beta live at 0 and 8, we can move them).
    # Or hold row_ptr in a YMM/XMM register for loop1?
    #
    # Simplest robust approach: compute row_ptr = A_base + (i * n * 8) each iteration
    # using: mov %r14, %rax; imul %r12, %rax; lea (%rsi,%rax,8), %rbp
    # An imul per row is fine; not a hot inner loop for large n actually.

    # Let's go with: compute row pointer once using lea+imul per row.

    # Reset loop 1 with proper setup:
    #   %rax = scratch for imul
    #   %r13 = i (going up)
    #   %r14 = j (going up)
    #   Keep all bases fixed.

    xorq    %r13, %r13            # i = 0

.L_loop1_i:
    cmpq    %r12, %r13
    jge     .L_loop1_done

    # Compute row_ptr = A + i * n * 8
    movq    %r13, %rax
    imulq   %r12, %rax            # i * n
    leaq    (%rsi, %rax, 8), %rbp # row_ptr

    # Broadcast u1[i], u2[i]
    vmovsd  (%rdx, %r13, 8), %xmm6
    vbroadcastsd %xmm6, %ymm6
    vmovsd  (%r8, %r13, 8), %xmm7
    vbroadcastsd %xmm7, %ymm7

    # Inner loop over j: vectorized in 4's, then scalar tail
    xorq    %r14, %r14            # j

.L_loop1_j_vec:
    movq    %r12, %rax
    subq    %r14, %rax            # remaining = n - j
    cmpq    $4, %rax
    jl      .L_loop1_j_scalar

    vmovupd (%rbp, %r14, 8), %ymm2       # A[i][j..j+3]
    vbroadcastsd (%rcx, %r14, 8), %ymm3  # v1[j]
    vbroadcastsd (%r9, %r14, 8), %ymm4   # v2[j]
    # Actually we want v1[j..j+3], not broadcast. Use vmovupd.
    vmovupd (%rcx, %r14, 8), %ymm3       # v1[j..j+3]
    vmovupd (%r9, %r14, 8), %ymm4        # v2[j..j+3]
    vmulpd  %ymm3, %ymm6, %ymm3          # u1[i]*v1[j..j+3]
    vfmadd231pd %ymm4, %ymm7, %ymm3      # += u2[i]*v2[j..j+3]
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp, %r14, 8)
    addq    $4, %r14
    jmp     .L_loop1_j_vec

.L_loop1_j_scalar:
    cmpq    %r12, %r14
    jge     .L_loop1_row_done

    vmovsd  (%rbp, %r14, 8), %xmm2
    vmovsd  (%rcx, %r14, 8), %xmm3
    vmovsd  (%r9, %r14, 8), %xmm4
    vmulsd  %xmm3, %xmm6, %xmm3          # Note: xmm6/xmm7 are full ymm broadcast,
                                         # but scalar ops use low 64 bits only — OK.
    vfmadd231sd %xmm4, %xmm7, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbp, %r14, 8)
    addq    $1, %r14
    jmp     .L_loop1_j_scalar

.L_loop1_row_done:
    addq    $1, %r13
    jmp     .L_loop1_i

.L_loop1_done:

    # ================================================================
    # Loop 2 & 3 combined:
    #   sum_j A[j][i] * y[j]
    #   x[i] += beta * sum + z[i]
    # ================================================================
    # x[i] += beta * sum_j A[j][i]*y[j] + z[i]
    # Column i of A: element (j,i) is at A[j*n + i].
    # We iterate j from 0..n-1, accumulating into sum, vectorized would require
    # stride access — scalar is fine, or we can vectorize along j with gather.
    # Keep simple scalar for correctness, but attempt moderate vectorization
    # using AVX2 gathers — or just scalar to be safe and correct.
    #
    # We'll do it scalar but efficiently.

    xorq    %r13, %r13            # i = 0

.L_loop2_i:
    cmpq    %r12, %r13
    jge     .L_loop2_done

    # sum = 0
    vxorpd  %ymm1, %ymm1, %ymm1

    # Iterate j
    xorq    %r14, %r14           # j = 0

.L_loop2_j:
    cmpq    %r12, %r14
    jge     .L_loop2_acc

    # A[j*n + i] at A + (j*n + i)*8
    movq    %r14, %rax
    imulq   %r12, %rax
    addq    %r13, %rax           # j*n + i
    vmovsd  (%rsi, %rax, 8), %xmm0     # A[j][i]
    vmulsd  (%r10, %r14, 8), %xmm0, %xmm0   # * y[j]
    vaddsd  %xmm0, %xmm1, %xmm1
    addq    $1, %r14
    jmp     .L_loop2_j

.L_loop2_acc:
    # x[i] = x[i] + beta*sum + z[i]
    vmulsd  %xmm1, 8(%rsp), %xmm1   # beta * sum
    vmovsd  (%r15, %r13, 8), %xmm0  # x[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r11, %r13, 8), %xmm1  # z[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15, %r13, 8)

    addq    $1, %r13
    jmp     .L_loop2_i

.L_loop2_done:

    # ================================================================
    # Loop 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ================================================================
    xorq    %r13, %r13           # i = 0

.L_loop4_i:
    cmpq    %r12, %r13
    jge     .L_loop4_done

    # row_ptr = A_base + i*n*8
    movq    %r13, %rax
    imulq   %r12, %rax
    leaq    (%rsi, %rax, 8), %rbp

    # Vectorized dot product
    vxorpd  %ymm1, %ymm1, %ymm1   # acc
    xorq    %r14, %r14            # j

.L_loop4_j_vec:
    movq    %r12, %rax
    subq    %r14, %rax
    cmpq    $4, %rax
    jl      .L_loop4_j_scalar

    vmovupd (%rbp, %r14, 8), %ymm0        # A[i][j..j+3]
    vmovupd (%r15, %r14, 8), %ymm2        # x[j..j+3]
    vmulpd  %ymm0, %ymm2, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    addq    $4, %r14
    jmp     .L_loop4_j_vec

.L_loop4_j_scalar:
    cmpq    %r12, %r14
    jge     .L_loop4_acc

    vmovsd  (%rbp, %r14, 8), %xmm0
    vmulsd  (%r15, %r14, 8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    addq    $1, %r14
    jmp     .L_loop4_j_scalar

.L_loop4_acc:
    # Reduce ymm1 (4 doubles) to scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, %xmm3, %xmm3     # no, just use low double of xmm1
    # vhaddpd puts sum in low 64 bits of xmm1
    # w[i] += alpha * sum
    vmulsd  %xmm1, 0(%rsp), %xmm0   # alpha * sum
    vmovsd  (%rbx, %r13, 8), %xmm1  # w[i]
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%rbx, %r13, 8)

    addq    $1, %r13
    jmp     .L_loop4_i

.L_loop4_done:

    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
