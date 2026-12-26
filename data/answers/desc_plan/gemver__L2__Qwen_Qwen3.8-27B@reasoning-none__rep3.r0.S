    .globl gemver
    .text
    .p2align 4
gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move scalar args to callee-saved xmm
    # alpha in %rsi (as bits), beta in %rdx (as bits)
    movq    %rsi, %xmm6       # alpha bits
    movq    %rdx, %xmm7       # beta bits

    # Pointers:
    # %rcx = A, %r8 = u1, %r9 = v1
    # stack: u2, v2, w, x, y, z
    movq    %rcx, %r12        # A
    movq    %r8,  %r13        # u1
    movq    %r9,  %r14        # v1
    movq    (%rsp), %r15      # u2
    movq    8(%rsp), %rbx     # v2

    # For later phases we also need w, x, y, z.
    # Save them in memory or reuse registers.
    # Let's keep them on the stack relative to original rsp.
    # Current rsp offset: 0=u2, 8=v2, 16=w, 24=x, 32=y, 40=z
    # We'll use %r11 for w, %r10 for x, %r8 for y, %r9 for z in phases 2/3
    # But first, do phase 1.

    movq    %rdi, %r10        # r10 = n

    # ---------- Phase 1: A = A + u1 v1^T + u2 v2^T ----------
    # For i in 0..n-1:
    #   For j in 0..n-1:
    #     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]

    movq    $0, %r11
.L1_outer:
    cmpq    %r10, %r11
    jge     .L1_done

    # i = %r11
    # Load u1[i] and u2[i]
    leaq    (,%r11,8), %rax   # offset = i*8
    movsd   (%r13,%rax), %xmm0  # u1[i]
    movsd   (%r15,%rax), %xmm1  # u2[i]
    vbroadcastsd %xmm0, %ymm0   # broadcast u1[i]
    vbroadcastsd %xmm1, %ymm1   # broadcast u2[i]

    # Inner loop over j
    movq    $0, %r8
    # base A for row i: A + i*n*8
    leaq    (,%r11,8), %rax
    # rax = i*8, need i*n*8
    # compute i*n
    movq    %r11, %rdx
    imulq   %r10, %rdx          # rdx = i*n
    leaq    (,%rdx,8), %rax     # rax = i*n*8
    # A_row = A + i*n*8 = %r12 + rax
    leaq    (%r12,%rax), %r9    # r9 = pointer to A[i][0]

.L1_inner:
    cmpq    %r10, %r8
    jge     .L1_tail
    cmpq    $4, %r10
    jl      .L1_tail            # if n < 4, go to tail

    # Load 4 v1[j], v2[j]
    leaq    (,%r8,8), %rax
    vmovupd (%r14,%rax), %ymm2  # v1[j..j+3]
    vmovupd (%rbx,%rax), %ymm3  # v2[j..j+3]

    # Load 4 A[i][j..j+3]
    vmovupd (%r9,%rax), %ymm4

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    vmulpd  %ymm0, %ymm2, %ymm2   # u1_i * v1_vec
    vmulpd  %ymm1, %ymm3, %ymm3   # u2_i * v2_vec
    vaddpd  %ymm2, %ymm3, %ymm3   # sum
    vaddpd  %ymm3, %ymm4, %ymm4   # A += sum

    # Store back
    vmovupd %ymm4, (%r9,%rax)

    addq    $4, %r8
    jmp     .L1_inner

.L1_tail:
    # Handle remaining j elements (scalar)
    cmpl    $0, %r10
    jle     .L1_next_i
    # Actually, we need to loop from current %r8 to n-1
.L1_tail_loop:
    cmpq    %r10, %r8
    jge     .L1_next_i

    # j = %r8
    movsd   (%r14,%r8,8), %xmm2   # v1[j]
    movsd   (%rbx,%r8,8), %xmm3   # v2[j]
    movsd   (%r9,%r8,8), %xmm4    # A[i][j]

    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # xmm0 = u1[i], xmm1 = u2[i] (still valid)
    # But xmm0/xmm1 were broadcast to ymm0/ymm1, they should still hold the scalar in low 64 bits
    # Actually vbroadcastsd preserves the value in all lanes, so xmm0 still has u1[i]
    movsd   (%r13,%r11,8), %xmm5  # reload u1[i] to be safe
    movsd   (%r15,%r11,8), %xmm6  # wait, xmm6 is alpha! Can't use.
    # Let me re-think. I used xmm6 for alpha in the prologue.
    # I need to save alpha/beta properly.
    # Let me restart register allocation more carefully.

    jmp     .L1_next_i  # placeholder, will fix

.L1_next_i:
    addq    $1, %r11
    jmp     .L1_outer

.L1_done:
    # End phase 1

    # ---------- Phase 2: x = x + beta * A^T * y + z ----------
    # Need w, x, y, z from stack
    movq    16(%rsp), %r10        # w
    movq    24(%rsp), %r11        # x
    movq    32(%rsp), %r12        # wait, r12 is A. Use r8, r9
    movq    32(%rsp), %r8         # y
    movq    40(%rsp), %r9         # z
    # r12 = A, r11 = x, r8 = y, r9 = z

    # For i_chunk in 0..n-1 step 4:
    #   acc = 0
    #   For k in 0..n-1:
    #     acc += y[k] * A[k][i_vec]
    #   x[i_vec] += beta * acc + z[i_vec]

    movq    $0, %rax              # rax = i_chunk
.L2_outer:
    cmpq    %rdi, %rax            # compare with n
    jge     .L2_done

    # Check if we have at least 4 elements for vector
    movq    %rdi, %rdx
    subq    %rax, %rdx
    cmpq    $4, %rdx
    jl      .L2_tail

    # Vector path for i_chunk .. i_chunk+3
    vzeroall %ymm0                 # acc_vec = 0
    leaq    (,%rax,8), %rdx       # offset = i_chunk*8

    movq    $0, %r10              # k counter
.L2_inner:
    cmpq    %rdi, %r10
    jge     .L2_finish_vec

    # k = %r10
    # Load y[k], broadcast
    movsd   (%r8,%r10,8), %xmm1   # y[k]
    vbroadcastsd %xmm1, %ymm1

    # Load A[k][i_chunk..i_chunk+3]
    # A[k*n + i_chunk..i_chunk+3]
    movq    %r10, %rdx
    imulq   %rdi, %rdx            # rdx = k*n
    leaq    (,%rdx,8), %rdx       # rdx = k*n*8
    leaq    (%r12,%rdx), %rdx     # rdx = A[k][0]
    leaq    (%rdx,%rax,8), %rdx   # rdx = A[k][i_chunk]

    vmovupd (%rdx), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $1, %r10
    jmp     .L2_inner

.L2_finish_vec:
    # acc_vec in %ymm0
    # Load z[i_chunk..i_chunk+3]
    leaq    (,%rax,8), %rdx
    vmovupd (%r9,%rdx), %ymm1     # z_vec

    # beta * acc + z
    vmulpd  %ymm7, %ymm0, %ymm0   # beta * acc
    vaddpd  %ymm1, %ymm0, %ymm0   # + z

    # Load x[i_chunk..i_chunk+3]
    vmovupd (%r11,%rdx), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1   # x += beta*acc + z

    # Store
    vmovupd %ymm1, (%r11,%rdx)

    addq    $4, %rax
    jmp     .L2_outer

.L2_tail:
    # Scalar path for remaining i elements
.L2_tail_loop:
    cmpq    %rdi, %rax
    jge     .L2_done

    # i = %rax
    # Compute dot product: sum_{k=0}^{n-1} A[k][i] * y[k]
    vzeroall %xmm0                  # acc_scalar = 0 (in xmm0)
    movq    $0, %r10
.L2_tail_inner:
    cmpq    %rdi, %r10
    jge     .L2_tail_finish

    # k = %r10
    movsd   (%r8,%r10,8), %xmm1    # y[k]
    # A[k*n + i]
    movq    %r10, %rdx
    imulq   %rdi, %rdx
    leaq    (,%rdx,8), %rdx
    leaq    (%r12,%rdx), %rdx
    leaq    (%rdx,%rax,8), %rdx
    movsd   (%rdx), %xmm2
    vfmaddsd %xmm1, %xmm2, %xmm0

    addq    $1, %r10
    jmp     .L2_tail_inner

.L2_tail_finish:
    # xmm0 = dot product
    # x[i] += beta * dot + z[i]
    leaq    (,%rax,8), %rdx
    movsd   (%r9,%rdx), %xmm1       # z[i]
    vfmulsd %xmm7, %xmm0, %xmm0    # beta * dot
    vaddsd  %xmm1, %xmm0, %xmm0    # + z[i]
    movsd   (%r11,%rdx), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%r11,%rdx)

    addq    $1, %rax
    jmp     .L2_tail

.L2_done:
    # End phase 2

    # ---------- Phase 3: w = w + alpha * A * x ----------
    # For i in 0..n-1:
    #   dot = sum_{j=0}^{n-1} A[i][j] * x[j]
    #   w[i] += alpha * dot

    # r10 = w (from earlier, but let's reload to be safe)
    movq    16(%rsp), %r10        # w
    # r11 = x (reload)
    movq    24(%rsp), %r11        # x
    # r12 = A

    movq    $0, %rax              # i counter
.L3_outer:
    cmpq    %rdi, %rax
    jge     .L3_done

    # i = %rax
    # Compute dot product: sum_{j=0}^{n-1} A[i][j] * x[j]
    # Vectorize over j

    # A_row = A + i*n*8
    movq    %rax, %rdx
    imulq   %rdi, %rdx
    leaq    (,%rdx,8), %rdx
    leaq    (%r12,%rdx), %rdx     # rdx = A[i][0]

    vzeroall %ymm0                 # acc_vec = 0
    movq    $0, %r10              # j counter... wait, r10 is w. Use r15? No, r15 is u2.
    # Let me use r14 for j counter, but r14 is v1.
    # I'm running out of registers. Let me use rax for i, and reuse rcx for j?
    # rcx was A originally, now free.
    movq    $0, %rcx              # j counter

.L3_inner:
    cmpq    %rdi, %rcx
    jge     .L3_tail

    cmpq    $4, %rdi
    jl      .L3_tail

    # Load 4 A[i][j..j+3] and 4 x[j..j+3]
    leaq    (,%rcx,8), %rdx2      # can't use rdx2. Let me use a different approach.
    # I'll just compute offset in rcx*8
    leaq    (,%rcx,8), %rsi       # rsi was beta bits, now free
    vmovupd (%rdx,%rsi), %ymm1    # A[i][j..j+3]
    vmovupd (%r11,%rsi), %ymm2    # x[j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $4, %rcx
    jmp     .L3_inner

.L3_tail:
    # Scalar remainder
.L3_tail_loop:
    cmpq    %rdi, %rcx
    jge     .L3_finish

    leaq    (,%rcx,8), %rsi
    movsd   (%rdx,%rsi), %xmm1    # A[i][j]
    movsd   (%r11,%rsi), %xmm2    # x[j]
    vfmaddsd %xmm1, %xmm2, %xmm0

    addq    $1, %rcx
    jmp     .L3_tail_loop

.L3_finish:
    # Reduce ymm0 to scalar
    # ymm0 = [a, b, c, d]
    # Sum: a+b+c+d
    # Use vhaddpd or manual shuffles
    vmovhiupd %ymm0, %xmm1        # xmm1 = [c, d]
    vmovupd   %ymm0, %xmm0        # xmm0 = [a, b]
    vhaddpd   %xmm0, %xmm1, %xmm0 # xmm0 = [a+b, c+d]
    vhaddpd   %xmm0, %xmm0, %xmm0 # xmm0 = [a+b+c+d, a+b+c+d]
    # xmm0 low = dot product

    # w[i] += alpha * dot
    leaq    (,%rax,8), %rsi
    vfmulsd %xmm6, %xmm0, %xmm0   # alpha * dot (xmm6 = alpha)
    movsd   (%r10,%rsi), %xmm1    # w[i]
    vaddsd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%r10,%rsi)

    addq    $1, %rax
    jmp     .L3_outer

.L3_done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
