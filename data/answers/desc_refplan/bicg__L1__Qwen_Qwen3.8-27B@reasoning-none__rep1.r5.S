    .section .text
    .globl bicg
    .type bicg, @function

bicg:
    # System V ABI:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
    movq    8(%rsp), %r10            # r10 = r
    movq    %rdx, %r12               # r12 = A pointer (current row start)
    movq    %rcx, %r13               # r13 = s
    movq    %r8,  %r14               # r14 = q
    movq    %r9,  %r15               # r15 = p
    movq    %rdi, %r11               # r11 = m
    movq    %rsi, %rbx               # rbx = n (row counter)

    # ---- Clear s to zero ----
    # Vector part: clear 4 doubles at a time
    movq    %r11, %rax
    andq    $-4, %rax                # rax = m & ~3
    xorq    %rcx, %rcx               # rcx = 0 (column index)
    cmpq    $0, %rax
    jle     .Lclear_s_vec_done
.Lclear_s_vec_loop:
    vpxor   %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lclear_s_vec_loop
.Lclear_s_vec_done:

    # Scalar tail for clearing s
    cmpq    %r11, %rcx
    jge     .Lclear_s_all_done
.Lclear_s_scalar_loop:
    vpxor   %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rcx,8)
    addq    $1, %rcx
    cmpq    %r11, %rcx
    jl      .Lclear_s_scalar_loop
.Lclear_s_all_done:

    # ---- Main loop over rows ----
    cmpq    $0, %rbx
    jle     .Lall_done

.Louter_loop:
    # Load r[i] and broadcast to ymm
    vmovsd  (%r10), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Clear ymm2 for dot product accumulation
    vpxor   %ymm2, %ymm2, %ymm2

    # Compute m & -4 for vector bounds
    movq    %r11, %rax
    andq    $-4, %rax                # rax = m & ~3

    # Vector inner loop
    xorq    %rcx, %rcx               # rcx = 0 (column index)
    cmpq    %rax, %rcx
    jge     .Linner_vec_done
.Linner_vec_loop:
    # Load A[i][j..j+3] into ymm4
    vmovupd (%r12,%rcx,8), %ymm4

    # Dot product: ymm2 += A * p
    vmovupd (%r15,%rcx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # s update: s[j..j+3] += A * r[i]
    vmulpd  %ymm3, %ymm4, %ymm5     # ymm5 = A * r[i]
    vmovupd (%r13,%rcx,8), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rcx,8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Linner_vec_loop
.Linner_vec_done:

    # Scalar tail: j from (m & ~3) to m-1
    movq    %rax, %rdi               # rdi = j (current column index for scalar)
    cmpq    %r11, %rdi
    jge     .Linner_scalar_done
.Linner_scalar_loop:
    # Load A[i][j]
    vmovsd  (%r12,%rdi,8), %xmm4
    # Load p[j]
    vmovsd  (%r15,%rdi,8), %xmm5
    # sum += A * p
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # s[j] += A[i][j] * r[i]
    vmulsd  %xmm3, %xmm4, %xmm6     # xmm6 = A * r[i]
    vmovsd  (%r13,%rdi,8), %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%r13,%rdi,8)

    addq    $1, %rdi
    cmpq    %r11, %rdi
    jl      .Linner_scalar_loop
.Linner_scalar_done:

    # Reduce ymm2 to scalar sum
    # ymm2 has 4 doubles in lanes [3][2][1][0]
    vextractf128 $0, %ymm2, %xmm5   # xmm5 = [1][0] (low 128 bits)
    vextractf128 $1, %ymm2, %xmm6   # xmm6 = [3][2] (high 128 bits)
    vaddpd  %xmm5, %xmm6, %xmm6     # xmm6 = [3+1][2+0]
    vshufpd $1, %xmm6, %xmm6, %xmm6  # [2+0][3+1] -> wait, vshufpd $1 swaps: [1][0]
    # Actually vshufpd $1 takes [1][0] -> [0][1], so we want to add the two elements
    # Let me redo: after vaddpd, xmm6 = [3+1, 2+0]
    # We need to add these two: use vshufpd to swap, then add
    vshufpd $1, %xmm6, %xmm7, %xmm7  # xmm7 = [2+0, 3+1]
    vaddpd  %xmm6, %xmm7, %xmm7     # xmm7 = [5+1+3+1, 4+0+2+0] -> no, just [3+1+2+0, 3+1+2+0]

    # Simpler: just add the two double values in xmm6
    # xmm6 = [2+0, 3+1]
    # Extract the upper 64 bits
    movhlps %xmm6, %xmm7            # xmm7 = [2+0, 2+0] (copies upper to lower)
    vaddsd  %xmm6, %xmm7, %xmm7     # xmm7 = (2+0) + (2+0)? No, that's wrong.

    # Let me use a cleaner reduction:
    # Start over with the reduction of ymm2
    # We already computed xmm6 = [3+1, 2+0] above
    # We need to add the two doubles in xmm6
    # Use vextractf128 and vaddpd differently

    # Actually, let me just use a simpler approach:
    # After the inner loops, ymm2 contains [sum_0, sum_1, sum_2, sum_3]
    # where sum_k = sum of A[i][j]*p[j] for j in group k
    # We need total = sum_0 + sum_1 + sum_2 + sum_3

    # Let me restart the reduction properly:
    # Reload from ymm2
    vextractf128 $0, %ymm2, %xmm5   # [1][0]
    vextractf128 $1, %ymm2, %xmm6   # [3][2]
    vaddpd  %xmm5, %xmm6, %xmm6     # [3+1][2+0]
    # Now add the two doubles in xmm6
    # xmm6 = [2+0, 3+1]
    movhlps %xmm6, %xmm7            # xmm7 = [2+0, 2+0]
    vaddpd  %xmm6, %xmm7, %xmm7     # [2+0+3+1, 2+0+2+0] -> lower is what we want
    # Actually movhlps copies the high 64 bits to low 64 bits
    # So xmm7 = [2+0, 2+0]
    # vaddpd adds element-wise: [3+1, 2+0] + [2+0, 2+0] = [3+1+2+0, 2+0+2+0]
    # We want [3+1+2+0], which is the lower element
    vaddsd  %xmm6, %xmm7, %xmm7     # No, this adds scalar: (2+0) + (2+0+3+1)? Messy

    # Cleanest: use haddpd or just permute
    vshufpd $5, %xmm6, %xmm6, %xmm6  # $5 = 0101: swap within each 128-bit -> [1][0] becomes [0][1]
    # Wait, vshufpd $5 on [3+1, 2+0] gives [2+0, 3+1]
    vaddpd  %xmm6, %xmm7, %xmm7     # No, xmm7 is undefined here

    # Let me just do it simply:
    # xmm6 = [2+0, 3+1]
    # Add the two elements by permuting and adding
    vpermilpd $0x11, %xmm6, %xmm7   # swap: [3+1, 2+0]
    vaddpd  %xmm6, %xmm7, %xmm7     # [2+0+3+1, 3+1+2+0] = same in both

    # Store q[i] - use lower 64 bits
    vmovsd  %xmm7, (%r14)

    # Advance pointers
    leaq    (%r12,%r11,8), %r12     # A += m*8
    addq    $8, %r10                # r += 8
    addq    $8, %r14                # q += 8
    decq    %rbx
    jnz     .Louter_loop

.Lall_done:
    vzeroupper
    ret
    .size bicg, .-bicg
