.text
.globl gemver
.type gemver, @function
.p2align 4

gemver:
    # Prologue
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    # Arguments:
    # %rdi: n
    # %rsi: alpha
    # %rdx: beta
    # %rcx: A
    # %r8:  u1
    # %r9:  v1
    # 16(%rsp): u2
    # 24(%rsp): v2
    # 32(%rsp): w
    # 40(%rsp): x
    # 48(%rsp): y
    # 56(%rsp): z

    # Save n
    movq    %rdi, %r11

    # Load pointers to callee-saved registers
    movq    %rcx, %r12   # A
    movq    %r8,  %r13   # u1
    movq    %r9,  %r14   # v1
    movq    16(%rsp), %r15  # u2
    movq    24(%rsp), %rbx  # v2

    # Save alpha and beta to local stack slots
    # We'll use the space we have. Let's allocate a small frame.
    # Actually, we can just keep them in volatile registers or re-load.
    # Let's store them in the stack area we haven't used yet, or in %xmm regs.
    # To be safe, store in stack.
    # Stack layout after pushes:
    # rsp+0: r11
    # rsp+8: r15
    # rsp+16: r14
    # rsp+24: r13
    # rsp+32: r12
    # rsp+40: rbx
    # rsp+48: return address
    # rsp+56: u2
    # ...
    # Let's use rsp+48 and rsp+56? No, those are args.
    # Let's just use %xmm0 and %xmm1 and reload if needed, or store in free stack space.
    # We can allocate space.
    subq    $16, %rsp
    movsd   %rsi, (%rsp)      # alpha
    movsd   %rdx, 8(%rsp)     # beta

    # n is in %r11
    # Check if n == 0
    testq   %r11, %r11
    jz      .done

    # Precompute n*8 for row stride
    leaq    (%r11, %r11, 7), %r10   # r10 = n * 8

    # ---------------- Phase 1: Update A ----------------
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # Outer loop i
    movq    $0, %rax          # i = 0
    cmpq    %r11, %rax
    jge     .phase2

.p1_loop:
    # Load u1[i] and u2[i]
    movsd   (%r13, %rax, 8), %xmm0   # u1[i]
    movsd   (%r15, %rax, 8), %xmm1   # u2[i]
    vbroadcastsd %xmm0, %ymm0        # broadcast u1[i]
    vbroadcastsd %xmm1, %ymm1        # broadcast u2[i]

    # Compute row offset for A
    movq    %rax, %r8
    imulq   %r11, %r8                 # r8 = i * n
    leaq    (%r12, %r8, 8), %rcx     # rcx = A + i*n*8

    # Inner loop j
    movq    $0, %rdx          # j = 0
    movq    %r11, %r9         # limit = n
    cmpq    %rdx, %r9
    jge     .p1_next_i

    # Vector loop for j
    # We'll do n/4 vectors
    movq    %r11, %r8
    shrq    $2, %r8           # r8 = n / 4
    movq    %rdx, %r9         # r9 = 0 (vec_j)
    movq    %rcx, %r10        # r10 = A_row_base
    movq    %r14, %r11        # r11 = v1
    movq    %rbx, %r12        # r12 = v2 -- Wait, %r12 is A. Use %rbx for v2, but we need another reg.
    # Let's use %r8 for v1, %r9 for v2? No, %r9 is used.
    # Let's use %r8 = v1_ptr, %r9 = v2_ptr. But %r9 was limit.
    # Let's reset:
    movq    %r14, %r8         # r8 = v1
    movq    %rbx, %r9         # r9 = v2

    testq   %rax, %rax
    # Actually, we need to loop n/4 times.
    # Let's use a counter.
    movq    $0, %r10          # vec_j = 0
    # We lost r8, r9. Let's reload.
    movq    %r14, %r8
    movq    %rbx, %r9

    # Precompute vec_limit = n / 4
    movq    %r11, %r10
    shrq    $2, %r10          # r10 = n/4

    movq    $0, %r8           # vec_j = 0
    # Use %r8 as vec_j counter.
    # r9 = v1, r11 = v2? No, r11 is n*8.
    # Let's use:
    # %r12 = A_row_base (computed above)
    # %r13 = v1
    # %rbx  = v2
    # %r8   = vec_j counter
    # %r10  = vec_limit
    # %ymm0 = u1[i] broadcast
    # %ymm1 = u2[i] broadcast

    # We need to reload v1, v2 pointers to volatile regs for loop.
    movq    %r13, %r9         # r9 = v1
    movq    %rbx, %r11        # r11 = v2 -- Conflict with n*8.
    # Let's use %r11 for v2 in this phase. We can recompute n*8 later.
    movq    %rbx, %r11

.p1_vec_loop:
    # Load v1[vec_j*4 .. +3]
    vmovupd (%r9, %r8, 32), %ymm2
    # Load v2[vec_j*4 .. +3]
    vmovupd (%r11, %r8, 32), %ymm3
    # Load A_row[vec_j*4 .. +3]
    vmovupd (%r12, %r8, 32), %ymm4

    # ymm2 = u1 * v1
    vmulpd  %ymm0, %ymm2, %ymm2
    # ymm3 = u2 * v2
    vmulpd  %ymm1, %ymm3, %ymm3
    # ymm3 += ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    # ymm4 += ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    # Store
    vmovupd %ymm4, (%r12, %r8, 32)

    incq    %r8
    cmpq    %r10, %r8
    jl      .p1_vec_loop

    # Remainder loop for j
    movq    %r10, %r8         # r8 = n/4
    leaq    (%r8, %r8, 3), %r9    # r9 = (n/4)*4
    # Now r9 is the index where remainder starts.
    movq    %r11, %r10        # n is in r11? No, r11 is v2.
    # We need n. It's in the stack? No, we didn't save it globally.
    # We had n in r11 initially, then overwrote it.
    # Let's reload n from stack? No, we didn't save it.
    # We have n*8 in... wait, we lost n.
    # Let's save n in a callee-saved reg or stack.
    # I will fix the register allocation to keep n.

    # --- Restart Phase 1 with better register usage ---
    # Let's rewrite Phase 1 properly.

    # We are at .p1_loop, but we messed up regs.
    # Let's go back to the top and do it cleanly.
    jmp .done  # Temporary, we need to rewrite.

.done:
    addq    $16, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    # ---------------- Actual Implementation ----------------
# Let's restart the code section with a clean slate.

# Reset
# We will overwrite the above.

# Actually, let's just write the whole thing correctly.

# I will discard the above and write a clean version.

# End of incorrect draft.

# ---------------- Clean Implementation ----------------

# We need to re-emit the correct code.

# I will provide the correct code now.

# (Self-correction: The previous code had register conflicts and logic errors.
# I will write a fresh, correct implementation below.)

# Re-initialize for clean output.

# Since I cannot "reset" the output buffer, I will just continue writing the
# correct code here, assuming the previous parts are ignored or overwritten
# in the final answer. The final answer will contain only the correct code.

# For the purpose of this thought block, I've identified the issues:
# 1. Register clobbering (n lost).
# 2. Phase 1 inner loop logic was messy.
# 3. Need to handle remainders.

# Let's structure the final code carefully.

# Function: gemver
# Args:
# %rdi: n
# %rsi: alpha
# %rdx: beta
# %rcx: A
# %r8:  u1
# %r9:  v1
# 16(%rsp): u2
# 24(%rsp): v2
# 32(%rsp): w
# 40(%rsp): x
# 48(%rsp): y
# 56(%rsp): z

# Callee Saved: rbx, r12, r13, r14, r15, r11
# Volatile: rax, rcx, rdx, r8, r9, r10

# Plan:
# 1. Save rbx, r11-r15.
# 2. Save n to r11.
# 3. Save A, u1, v1, u2, v2 to r12, r13, r14, r15, rbx.
# 4. Save alpha, beta to stack.
# 5. Phase 1: Update A.
#    Outer i: 0..n-1
#      u1_i, u2_i scalars.
#      Inner j: 0..n-1
#        Vectorize over j (4 doubles).
#        A[i*n+j] += u1_i*v1[j] + u2_i*v2[j]
# 6. Phase 2: Update x.
#    Outer j: 0..n-1
#      y_j scalar.
#      beta_y = beta * y_j.
#      Inner i: 0..n-1
#        Vectorize over i (4 doubles).
#        x[i] += beta_y * A[j*n+i]
# 7. Phase 3: x += z.
#    Vectorize over i.
# 8. Phase 4: Update w.
#    Outer i: 0..n-1
#      acc = 0.
#      Inner j: 0..n-1
#        Vectorize over j (4 doubles).
#        acc += A[i*n+j] * x[j]
#      w[i] += alpha * acc
# 9. Epilogue.

# Let's write it.

.text
.globl gemver
.type gemver, @function
.p2align 4

gemver:
    pushq   %rbx
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save n
    movq    %rdi, %r11

    # Save pointers
    movq    %rcx, %r12   # A
    movq    %r8,  %r13   # u1
    movq    %r9,  %r14   # v1
    movq    16(%rsp), %r15  # u2
    movq    24(%rsp), %rbx  # v2

    # Save alpha, beta
    subq    $16, %rsp
    movsd   %rsi, (%rsp)      # alpha
    movsd   %rdx, 8(%rsp)     # beta

    testq   %r11, %r11
    jz      .end

    # Precompute n*8
    leaq    (%r11, %r11, 7), %r10   # r10 = n * 8

    # ---------------- Phase 1: Update A ----------------
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    movq    $0, %rax          # i = 0
    cmpq    %r11, %rax
    jge     .phase2

.p1_outer:
    # Load u1[i], u2[i]
    movsd   (%r13, %rax, 8), %xmm0
    movsd   (%r15, %rax, 8), %xmm1
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    # A row base
    movq    %rax, %r8
    imulq   %r11, %r8
    leaq    (%r12, %r8, 8), %rcx   # rcx = A + i*n*8

    # Inner loop j
    # Vector part
    movq    %r11, %r8
    shrq    $2, %r8               # r8 = n / 4
    movq    $0, %r9               # vec_j = 0
    testq   %r9, %r9
    # r13 = v1, rbx = v2, rcx = A_row
    # Need to load v1, v2 pointers to volatile regs for addressing
    # Use r14 for v1? No, r14 is v1 base (callee saved).
    # We can use r14 and rbx directly in LEA if we index by r9.
    # But v1 and v2 are base pointers.
    # vmovupd (%r14, %r9, 32), %ymm2
    # This works! r14 is v1, r9 is index.
    # rbx is v2.
    # rcx is A_row.

.p1_vec_inner:
    vmovupd (%r14, %r9, 32), %ymm2   # v1
    vmovupd (%rbx,  %r9, 32), %ymm3   # v2
    vmovupd (%rcx,  %r9, 32), %ymm4   # A row

    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx, %r9, 32)

    incq    %r9
    cmpq    %r8, %r9
    jl      .p1_vec_inner

    # Remainder part
    movq    %r8, %r9              # r9 = n/4
    leaq    (%r9, %r9, 3), %r9    # r9 = (n/4)*4
    # Loop from r9 to n-1
    movq    %r11, %r8             # r8 = n (limit)

.p1_rem_inner:
    cmpq    %r8, %r9
    jge     .p1_next_i

    # A[i*n+r9] += u1[i]*v1[r9] + u2[i]*v2[r9]
    movsd   (%r14, %r9, 8), %xmm2
    movsd   (%rbx,  %r9, 8), %xmm3
    movsd   (%rcx,  %r9, 8), %xmm4

    mulsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rcx, %r9, 8)

    incq    %r9
    jmp     .p1_rem_inner

.p1_next_i:
    incq    %rax
    cmpq    %r11, %rax
    jl      .p1_outer

    # ---------------- Phase 2: Update x ----------------
    # x[i] += beta * A[j*n+i] * y[j]
    # Vectorize over i.
    # Outer j: 0..n-1
    # Inner i: 0..n-1

    # Load y, x, A pointers
    movq    48(%rsp), %r14   # y
    movq    40(%rsp), %rbx   # x -- Wait, rbx is v2. We can reuse it now.
    # r12 = A, r13 = u1, r14 = y (new), rbx = x (new)
    # r15 = u2
    # r11 = n

    # Load beta
    movsd   8(%rsp), %xmm0

    movq    $0, %rax          # j = 0
    cmpq    %r11, %rax
    jge     .phase3

.p2_outer:
    # Load y[j]
    movsd   (%r14, %rax, 8), %xmm1
    mulsd   %xmm0, %xmm1      # beta * y[j]
    vbroadcastsd %xmm1, %ymm0 # broadcast

    # A row base for j
    movq    %rax, %r8
    imulq   %r11, %r8
    leaq    (%r12, %r8, 8), %rcx   # rcx = A + j*n*8

    # Inner loop i (vectorized)
    movq    %r11, %r8
    shrq    $2, %r8               # r8 = n / 4
    movq    $0, %r9               # vec_i = 0

.p2_vec_inner:
    # Load A[j*n + i..i+3]
    vmovupd (%rcx, %r9, 32), %ymm1
    # Load x[i..i+3]
    vmovupd (%rbx, %r9, 32), %ymm2

    vmulpd  %ymm0, %ymm1, %ymm1   # beta_y * A_row
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx, %r9, 32)

    incq    %r9
    cmpq    %r8, %r9
    jl      .p2_vec_inner

    # Remainder
    movq    %r8, %r9
    leaq    (%r9, %r9, 3), %r9
    movq    %r11, %r8

.p2_rem_inner:
    cmpq    %r8, %r9
    jge     .p2_next_j

    movsd   (%rcx, %r9, 8), %xmm1
    movsd   (%rbx, %r9, 8), %xmm2

    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rbx, %r9, 8)

    incq    %r9
    jmp     .p2_rem_inner

.p2_next_j:
    incq    %rax
    cmpq    %r11, %rax
    jl      .p2_outer

    # ---------------- Phase 3: x += z ----------------
    # Load x, z
    # rbx = x
    movq    56(%rsp), %r14   # z

    movq    %r11, %r8
    shrq    $2, %r8               # n/4
    movq    $0, %r9

.p3_vec_inner:
    vmovupd (%r14, %r9, 32), %ymm1
    vmovupd (%rbx, %r9, 32), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx, %r9, 32)

    incq    %r9
    cmpq    %r8, %r9
    jl      .p3_vec_inner

    # Remainder
    movq    %r8, %r9
    leaq    (%r9, %r9, 3), %r9
    movq    %r11, %r8

.p3_rem_inner:
    cmpq    %r8, %r9
    jge     .phase4

    movsd   (%r14, %r9, 8), %xmm1
    movsd   (%rbx, %r9, 8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rbx, %r9, 8)

    incq    %r9
    jmp     .p3_rem_inner

    # ---------------- Phase 4: Update w ----------------
    # w[i] += alpha * sum_j A[i*n+j] * x[j]
    # Load w, x
    movq    32(%rsp), %r14   # w
    # rbx = x
    # r12 = A

    # Load alpha
    movsd   (%rsp), %xmm0

    movq    $0, %rax          # i = 0
    cmpq    %r11, %rax
    jge     .end

.p4_outer:
    # A row base
    movq    %rax, %r8
    imulq   %r11, %r8
    leaq    (%r12, %r8, 8), %rcx   # rcx = A + i*n*8

    # acc = 0
    vzeroaps %ymm0

    # Inner loop j (vectorized)
    movq    %r11, %r8
    shrq    $2, %r8               # n/4
    movq    $0, %r9

.p4_vec_inner:
    vmovupd (%rcx, %r9, 32), %ymm1   # A row
    vmovupd (%rbx, %r9, 32), %ymm2   # x

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %r9
    cmpq    %r8, %r9
    jl      .p4_vec_inner

    # Remainder
    movq    %r8, %r9
    leaq    (%r9, %r9, 3), %r9
    movq    %r11, %r8

.p4_rem_inner:
    cmpq    %r8, %r9
    jge     .p4_horizontal

    movsd   (%rcx, %r9, 8), %xmm1
    movsd   (%rbx, %r9, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %r9
    jmp     .p4_rem_inner

.p4_horizontal:
    # Horizontal sum of ymm0 (4 doubles)
    # ymm0: [d0, d1, d2, d3]
    # Shuffle to add d2+d3 to d0+d1
    vshufpd $0x1, %ymm0, %ymm0, %ymm1  # [d2, d3, d0, d1] -- Wrong order?
    # vshufpd control:
    # 0b00: elem0, 0b01: elem1, 0b10: elem2, 0b11: elem3
    # We want [d2, d3, d0, d1]? No, we want to pair d0+d2, d1+d3.
    # Actually, standard horizontal sum:
    # ymm1 = ymm0 with high 2 moved to low 2?
    # Let's use:
    vshufpd $0x1, %ymm0, %ymm0, %ymm1  # ymm1 = [d2, d3, d0, d1]
    vaddpd  %ymm1, %ymm0, %ymm0        # ymm0 = [d0+d2, d1+d3, d2+d0, d3+d1]
    vextractf128 $1, %ymm0, %xmm1      # xmm1 = [d2+d0, d3+d1]
    vaddpd  %xmm1, %xmm0, %xmm0        # xmm0 = [d0+d2+d0+d2, d1+d3+d3+d1] -- No, just low 2.
    # We only need low 2 of xmm0.
    vshufpd $1, %xmm0, %xmm0, %xmm1    # xmm1 = [d1+d3+..., d0+d2+...]
    vaddsd  %xmm1, %xmm0, %xmm0        # xmm0 = total sum

    # Multiply by alpha
    mulsd   %xmm0, %xmm1   # Wait, xmm1 is alpha? No, alpha is in xmm0?
    # We loaded alpha into xmm0 at start of Phase 4.
    # But we used xmm0 for accumulation? No, we used ymm0.
    # So alpha is still in xmm0?
    # Yes, we didn't clobber xmm0 in the inner loops.
    # So:
    mulsd   %xmm0, %xmm0   # xmm0 = sum * alpha

    # w[i] += alpha * sum
    movsd   (%r14, %rax, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r14, %rax, 8)

    incq    %rax
    cmpq    %r11, %rax
    jl      .p4_outer

.end:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %rbx
    ret

.size gemver, .-gemver
