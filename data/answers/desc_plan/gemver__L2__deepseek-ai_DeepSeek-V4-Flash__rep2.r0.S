    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments
    movq    %rdi, %r12              # n
    movq    %rsi, %r13              # A
    # rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # stack: 8(rsp) = w, 16(rsp)=x, 24(rsp)=y, 32(rsp)=z
    movq    8(%rsp), %r14           # w
    movq    16(%rsp), %r15          # x
    movq    24(%rsp), %r10          # y
    movq    32(%rsp), %r11          # z

    # Save alpha and beta
    vmovsd  %xmm0, %xmm8
    vmovsd  %xmm1, %xmm9

    # Compute row stride bytes = n * 8
    movq    %r12, %rax
    shlq    $3, %rax                # rax = n*8
    movq    %rax, %rbp              # rbp = row_stride

    # ------------------------------------------------------------
    # Phase 1: A = A + u1 * v1^T + u2 * v2^T
    # ------------------------------------------------------------
    xorl    %ebx, %ebx              # i = 0
    movq    %r13, %rsi              # row_ptr = A (use rsi as temp)

.Lp1_outer:
    cmpq    %r12, %rbx
    jge     .Lp1_done

    # load u1[i] and u2[i]
    movq    %rbx, %rax
    shlq    $3, %rax
    movq    %rdx, %rcx              # rcx = u1 (already in rdx, but keep)
    vmovsd  (%rdx,%rax), %xmm0      # u1[i]
    vmovsd  (%r8,%rax), %xmm1       # u2[i]

    # broadcast
    vbroadcastsd %xmm0, %ymm2       # v_u1i
    vbroadcastsd %xmm1, %ymm3       # v_u2i

    # inner loop over columns
    xorl    %ebp, %ebp              # j = 0
    movq    %rsi, %rdi              # col_ptr = row_ptr (use rdi)

    # vector loop j + 4 <= n
    movq    %r12, %rax
    andq    $-4, %rax               # rax = n & ~3
    cmpq    %rax, %rbp
    jge     .Lp1_remain

.Lp1_vec_loop:
    # load v1[j..j+3], v2[j..j+3]
    movq    %rbp, %rcx
    shlq    $3, %rcx
    vmovupd (%r9,%rcx), %ymm4       # v1[j..j+3]  (r9 = v1)
    vmovupd (%r8,%rcx), %ymm5       # v2[j..j+3]  (but r8 is u2? wait)

    # Fix: we need v1 and v2 pointers — v1 is in rcx originally, v2 is r9.
    # Save them earlier: let's use r9 for v2, and we need v1 from rcx (original).
    # Actually original: rdx=u1, rcx=v1, r8=u2, r9=v2.
    # So v1 = rcx, v2 = r9.
    vmovupd (%rcx,%rcx), %ymm4      # v1[j..j+3] from rcx (but rcx was used for v1, okay)
    # Wait: rcx is v1 pointer, but we used rcx as temp above. We must be careful.
    # Let's use a different temp register. We'll use rdi as col_ptr, ok.
    # We'll reload v1 pointer from original rcx value? The original rcx was v1, but we clobbered rcx.
    # Save v1 pointer earlier: let's store v1 in a saved register. Use r9 already for v2.
    # We'll fix by using r9 for v2 and moving v1 to r8 (which was u2 but we no longer need u2 after loading 2 scalars).
    # Actually we need v1 and v2 for the full phase, so we must keep them.
    # Let's use: rcx = v1, r9 = v2, r8 = u2 (only needed for u2[i] once per row), rdx = u1.
    # After loading u1[i],u2[i] we can overwrite rdx and r8 if we save u1i and u2i in xmm registers.
    # We already have u1i in xmm0, u2i in xmm1 but we then broadcast into ymm2,ymm3 and we still need scalar forms for remainder. So keep xmm0 and xmm1 as scalars (or copy to xmm10, xmm11).

    # Let's rewrite phase 1 cleanly without clobbering important pointers.
    # We'll keep rdx=u1, r8=u2, rcx=v1, r9=v2. Use other regs for temps.
    # For index computation, use rbx for i, rbp for j.

    # Reload v1[j..j+3] (use rcx = v1)
    movq    %rbp, %rax
    shlq    $3, %rax
    vmovupd (%rcx,%rax), %ymm4      # v1[j..j+3]
    vmovupd (%r9,%rax), %ymm5       # v2[j..j+3]

    # Load A[row_ptr+j .. +3]
    vmovupd (%rdi), %ymm6           # A[i*n+j .. j+3]

    # compute A += u1i*v1 + u2i*v2
    vmulpd  %ymm2, %ymm4, %ymm7     # u1i*v1
    vmulpd  %ymm3, %ymm5, %ymm8     # u2i*v2
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm8, %ymm6, %ymm6
    vmovupd %ymm6, (%rdi)           # store back

    addq    $32, %rdi               # col_ptr += 4*8
    addq    $4, %rbp                # j += 4
    cmpq    %rax, %rbp
    jl      .Lp1_vec_loop

.Lp1_remain:
    # scalar remainder
.Lp1_rem_loop:
    cmpq    %r12, %rbp
    jge     .Lp1_next_row

    # compute index i*n + j
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %rbp, %rax
    shlq    $3, %rax                # byte offset

    # load A element
    vmovsd  (%r13,%rax), %xmm6
    # load v1[j], v2[j]
    movq    %rbp, %rsi
    shlq    $3, %rsi
    vmovsd  (%rcx,%rsi), %xmm7      # v1[j]
    vmovsd  (%r9,%rsi), %xmm8       # v2[j]

    # compute u1i*v1[j] + u2i*v2[j]  (scalars)
    vmovsd  %xmm0, %xmm10           # u1i
    vmovsd  %xmm1, %xmm11           # u2i
    vmulsd  %xmm7, %xmm10, %xmm7
    vmulsd  %xmm8, %xmm11, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r13,%rax)

    incq    %rbp
    jmp     .Lp1_rem_loop

.Lp1_next_row:
    # next row
    incq    %rbx
    addq    %rbp, %rsi              # rsi = row_ptr + row_stride (but rsi not maintained well)
    # Actually we should keep row_ptr incremented by row_stride.
    # Since we used rsi for row_ptr, but we also used rsi for temp.
    # Let's use a different register for row_ptr. We'll use r13 as base and compute byte offset each time.
    # Simpler: compute row_ptr = A + i*n*8 each outer loop.
    # Let's do that.

    # We need to recompute row_ptr = A + i*n*8
    movq    %rbx, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    leaq    (%r13,%rax), %rsi        # rsi = row_ptr
    movq    %rsi, %rdi               # col_ptr starts at row_ptr
    xorl    %ebp, %ebp               # j=0

    # also set up for vector loop again? Actually we handle in next iteration.
    # We'll just continue outer loop.

    jmp     .Lp1_outer

.Lp1_done:

    # ------------------------------------------------------------
    # Phase 2: x = x + beta * A^T * y + z
    # ------------------------------------------------------------
    # For each block of 4 columns, accumulate over all rows.
    # j_block = 0
    xorl    %ebx, %ebx              # j_block = 0

.Lp2_colblock:
    cmpq    %r12, %rbx
    jge     .Lp2_scalar_rem

    # check if we have at least 4 columns left
    leaq    4(%rbx), %rax
    cmpq    %r12, %rax
    ja      .Lp2_scalar_rem_direct   # if j+4 > n, go to scalar

    # initialize acc = 0
    vxorpd  %ymm6, %ymm6, %ymm6     # accumulator (4 doubles)

    # loop over rows i = 0 .. n-1
    xorl    %ebp, %ebp              # i = 0
    movq    %r13, %rsi              # row_ptr = A (base)
.Lp2_row_loop:
    cmpq    %r12, %rbp
    jge     .Lp2_row_done

    # load y[i]
    movq    %rbp, %rax
    shlq    $3, %rax
    vmovsd  (%r10,%rax), %xmm0      # y[i]
    vbroadcastsd %xmm0, %ymm0       # broadcast

    # load A[i*n + j_block .. j_block+3]
    movq    %rbp, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    shlq    $3, %rax                # byte offset
    vmovupd (%r13,%rax), %ymm1      # 4 A values

    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm6, %ymm6

    incq    %rbp
    jmp     .Lp2_row_loop

.Lp2_row_done:
    # after all rows, acc = ymm6
    # update x[j..j+3] = x + beta*acc + z
    leaq    (%r15,%rbx,8), %rsi     # x + j*8
    vmovupd (%rsi), %ymm2           # x[j..j+3]
    vmovsd  %xmm9, %xmm3            # beta
    vbroadcastsd %xmm9, %ymm3
    vmulpd  %ymm3, %ymm6, %ymm6     # beta*acc
    vaddpd  %ymm6, %ymm2, %ymm2
    leaq    (%r11,%rbx,8), %rsi     # z + j*8
    vmovupd (%rsi), %ymm4           # z[j..j+3]
    vaddpd  %ymm4, %ymm2, %ymm2
    leaq    (%r15,%rbx,8), %rsi
    vmovupd %ymm2, (%rsi)           # store back to x

    addq    $4, %rbx                # j_block += 4
    jmp     .Lp2_colblock

.Lp2_scalar_rem_direct:
    # handle remainder columns (1-3) – scalar loop
.Lp2_scalar_rem:
    cmpq    %r12, %rbx
    jge     .Lp2_done

    # For each single column j = rbx
    vxorpd  %xmm6, %xmm6, %xmm6     # acc = 0
    xorl    %ebp, %ebp              # i = 0
.Lp2_scalar_row:
    cmpq    %r12, %rbp
    jge     .Lp2_scalar_done

    # acc += A[i*n+j] * y[i]
    movq    %rbp, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    shlq    $3, %rax
    vmovsd  (%r13,%rax), %xmm0      # A[i,j]
    movq    %rbp, %rax
    shlq    $3, %rax
    vmovsd  (%r10,%rax), %xmm1      # y[i]
    vmulsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm6, %xmm6

    incq    %rbp
    jmp     .Lp2_scalar_row

.Lp2_scalar_done:
    # x[j] = x[j] + beta*acc + z[j]
    movq    %rbx, %rax
    shlq    $3, %rax
    vmovsd  (%r15,%rax), %xmm0      # x[j]
    vmovsd  %xmm9, %xmm1            # beta
    vmulsd  %xmm1, %xmm6, %xmm6     # beta*acc
    vaddsd  %xmm6, %xmm0, %xmm0
    vmovsd  (%r11,%rax), %xmm1      # z[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax)

    incq    %rbx
    jmp     .Lp2_scalar_rem

.Lp2_done:

    # ------------------------------------------------------------
    # Phase 3: w = w + alpha * A * x
    # ------------------------------------------------------------
    xorl    %ebx, %ebx              # i = 0

.Lp3_outer:
    cmpq    %r12, %rbx
    jge     .Lp3_done

    # compute row_ptr = A + i*n*8
    movq    %rbx, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    leaq    (%r13,%rax), %rsi       # row_ptr

    # accumulator = 0
    vxorpd  %ymm6, %ymm6, %ymm6

    # column loop with AVX
    xorl    %ebp, %ebp              # j = 0
    movq    %r12, %rax
    andq    $-4, %rax               # n & ~3
.Lp3_vec_loop:
    cmpq    %rax, %rbp
    jge     .Lp3_scalar_rem

    vmovupd (%rsi,%rbp,8), %ymm0    # A[i,j..j+3]
    leaq    (%r15,%rbp,8), %rdi
    vmovupd (%rdi), %ymm1           # x[j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm6, %ymm6

    addq    $4, %rbp
    jmp     .Lp3_vec_loop

.Lp3_scalar_rem:
    # horizontal add ymm6 -> scalar sum
    vhaddpd %ymm6, %ymm6, %ymm6
    vhaddpd %ymm6, %ymm6, %ymm6
    vmovddup %xmm6, %xmm7           # duplicate lower
    vaddsd  %xmm6, %xmm7, %xmm6     # sum of 4

    # scalar remainder
    cmpq    %r12, %rbp
    jge     .Lp3_scalar_done

.Lp3_scalar_loop:
    vmovsd  (%rsi,%rbp,8), %xmm0    # A[i,j]
    leaq    (%r15,%rbp,8), %rdi
    vmovsd  (%rdi), %xmm1           # x[j]
    vmulsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm6, %xmm6
    incq    %rbp
    cmpq    %r12, %rbp
    jl      .Lp3_scalar_loop

.Lp3_scalar_done:
    # w[i] = w[i] + alpha * sum
    vmovsd  %xmm8, %xmm0            # alpha
    vmulsd  %xmm6, %xmm0, %xmm0     # alpha*sum
    movq    %rbx, %rax
    shlq    $3, %rax
    vmovsd  (%r14,%rax), %xmm1      # w[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax)

    incq    %rbx
    jmp     .Lp3_outer

.Lp3_done:

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size gemver, .-gemver
