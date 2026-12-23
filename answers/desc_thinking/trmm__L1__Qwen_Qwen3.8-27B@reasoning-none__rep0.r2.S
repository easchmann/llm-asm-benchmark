.text
.globl trmm
.type trmm, @function

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Args (System V):
    # rdi = m, rsi = n, xmm0 = alpha, rcx = A, r8 = B

    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rcx, %r14        # r14 = A
    movq    %r8,  %r15        # r15 = B

    # Save alpha on stack (xmm0 is caller-saved)
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)     # [rsp] = alpha

    # i = 0
    xorl    %eax, %eax        # rax = i

.i_loop:
    cmpq    %rax, %r12        # i >= m?
    jge     .done

    # We need to process row i of B.
    # The formula is:
    # B[i][j] <- alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
    #
    # Let's rewrite this as:
    # B[i][j] = alpha * B[i][j] + alpha * sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    #
    # However, note that the sum only involves k > i.
    # We can compute the sum for all j in parallel if we process column by column?
    # Or we can do it row by row.
    # Since A is unit lower triangular, A[k][i] is non-zero for k >= i.
    # But the diagonal is 1 and we are summing from k=i+1, so we exclude the diagonal.
    #
    # Let's think about the data access pattern.
    # For a fixed i, we need:
    # 1. A[k][i] for k = i+1 to m-1
    # 2. B[k][j] for k = i+1 to m-1, for each j
    #
    # This is essentially: B[0:i, j] -= alpha * A[0:i, i] * B[i:, j] ? No, that's not right.
    #
    # Let's stick to the direct implementation but optimize the inner loop.
    #
    # For a fixed i and k, we need to update all j:
    # B[i][j] += alpha * A[k][i] * B[k][j]
    #
    # We can use AVX to process 4 doubles at a time.
    #
    # Let's restructure:
    # For i = 0 to m-1:
    #   For k = i+1 to m-1:
    #     a_ki = A[k][i]
    #     For j = 0 to n-1 (in chunks of 4):
    #       B[i][j:j+4] += alpha * a_ki * B[k][j:j+4]
    #
    # But wait, B[i][j] is also multiplied by alpha at the end!
    # B[i][j] <- alpha * (B[i][j] + sum ...)
    # This means we must scale the original B[i][j] by alpha too.
    #
    # We can do:
    # 1. First, scale B[i][j] by alpha for all j.
    # 2. Then, for each k > i, add alpha * A[k][i] * B[k][j] to B[i][j].
    #
    # Step 1: Scale B[i][j] by alpha
    # Step 2: Accumulate the contributions from k > i

    # rbx = pointer to B[i][0] = B + i * n * 8
    movq    %rax, %rcx        # rcx = i
    imulq   %r13, %rcx        # rcx = i * n
    leaq    (%r15, %rcx, 8), %rbx   # rbx = &B[i][0]

    # Step 1: Scale B[i][j] by alpha for all j
    # We can do this in the same loop where we process k, but it's cleaner to do it once.
    # Actually, let's just scale it once before the k loop.
    
    # j = 0
    xorl    %edx, %edx        # edx = j (for scaling B[i])
    movsd   (%rsp), %xmm0     # xmm0 = alpha (we'll reuse xmm0 for alpha)

.scale_b_i:
    cmpq    %r13, %rdx        # j >= n?
    jge     .scale_done

    # B[i][j] *= alpha
    # But we need to be careful: we're overwriting B[i][j], but we don't need the old value later for this i.
    movsd   (%rbx, %rdx, 8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rbx, %rdx, 8)

    addq    $1, %rdx
    jmp     .scale_b_i

.scale_done:
    # Now B[i][j] = alpha * original_B[i][j]
    # Now we need to add: alpha * sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    
    # k = i + 1
    leaq    1(%rax), %r11     # r11 = k

.k_loop:
    cmpq    %r12, %r11        # k >= m?
    jge     .next_i

    # Load A[k][i] = *(A + (k*m + i) * 8)
    movq    %r11, %rcx        # rcx = k
    imulq   %r12, %rcx        # rcx = k * m
    addq    %rax, %rcx        # rcx = k * m + i
    movsd   (%r14, %rcx, 8), %xmm5   # xmm5 = A[k][i]

    # Compute alpha * A[k][i]
    movsd   (%rsp), %xmm6
    mulsd   %xmm5, %xmm6      # xmm6 = alpha * A[k][i]

    # Now for each j in 0..n-1:
    #   B[i][j] += xmm6 * B[k][j]
    
    # B[k][j] is at B + (k*n + j) * 8
    movq    %r11, %rcx        # rcx = k
    imulq   %r13, %rcx        # rcx = k * n
    leaq    (%r15, %rcx, 8), %r10   # r10 = &B[k][0]

    # j = 0
    xorl    %edx, %edx        # edx = j

.j_loop:
    cmpq    %r13, %rdx        # j >= n?
    jge     .k_next

    # B[i][j] += xmm6 * B[k][j]
    movsd   (%r10, %rdx, 8), %xmm7   # xmm7 = B[k][j]
    mulsd   %xmm6, %xmm7              # xmm7 = alpha * A[k][i] * B[k][j]
    movsd   (%rbx, %rdx, 8), %xmm8    # xmm8 = B[i][j]
    addsd   %xmm7, %xmm8              # xmm8 = B[i][j] + ...
    movsd   %xmm8, (%rbx, %rdx, 8)    # B[i][j] = xmm8

    addl    $1, %edx          # j++
    jmp     .j_loop

.k_next:
    leaq    1(%r11), %r11     # k++
    jmp     .k_loop

.next_i:
    addq    $1, %rax          # i++
    jmp     .i_loop

.done:
    addq    $16, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size trmm, .-trmm
