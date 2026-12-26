    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V calling convention:
    # rdi = n
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y
    # xmm0 = alpha
    # xmm1 = beta

    movq  %rdi, %r12          # n
    movq  %rsi, %r13          # A row pointer
    movq  %rdx, %r14          # B row pointer

    # Compute n_vec = n & ~3 (largest multiple of 4 <= n)
    movq  %r12, %r15
    andq  $-4, %r15           # r15 = n & ~3

    # i = 0
    xorl  %r11d, %r11d

.Lrow_loop:
    cmpq  %r12, %r11
    jge   .Ldone

    # For row r11:
    # Compute dot products:
    # sum_A = dot(A_row, x)
    # sum_B = dot(B_row, x)

    # Accumulators in ymm2, ymm3
    vpxor   %ymm2, %ymm2, %ymm2      # clear ymm2 (accumulator for A)
    vpxor   %ymm3, %ymm3, %ymm3      # clear ymm3 (accumulator for B)

    # j = 0, step 4
    xorl  %r13d, %r13d        # j = 0 (using r13 as j counter temporarily)

.Lvec_loop:
    cmpq  %r15, %r13
    jge   .Lvec_done

    # Load x[j..j+3], A_row[j..j+3], B_row[j..j+3]
    # A_row is at r14 (B pointer? No, wait)
    # Let's re-map:
    # rsi (original) -> A, but I used r13 as j counter.
    # I need A and B row pointers.
    # Original A was in rsi, B in rdx.
    # In previous code, I moved rsi->r13 and rdx->r14 at the start.
    # BUT then I overwrote r13 with j counter! That was the bug.
    # Let's use r14 for A row base and r15 for B row base? No, r15 is n_vec.
    # Let's use r14 for A and r15 for B? No, r15 is n_vec.
    # Let's use different registers for row pointers.
    # r12 = n
    # r14 = A row pointer
    # r15 = B row pointer
    # r16 = n_vec
    # r11 = i
    # r13 = j (inner loop counter)

    # Restart register allocation to be safe:
    # r12 = n
    # r14 = A current row
    # r15 = B current row
    # r16 = n_vec
    # r11 = i
    # r13 = j

    # I will rewrite the whole thing with correct register usage.

    # Actually, I can't just rewrite in the middle. I will output the corrected full file.

    .globl gesummv
    .type gesummv, @function

gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    movq  %rdi, %r12          # r12 = n
    movq  %rsi, %r14          # r14 = A
    movq  %rdx, %r15          # r15 = B
    # r8 = x, r9 = y, rcx = tmp

    # n_vec = n & ~3
    movq  %r12, %r16
    andq  $-4, %r16           # r16 = n_vec

    xorl  %r11d, %r11d        # i = 0

.Lrow_loop:
    cmpq  %r12, %r11
    jge   .Ldone

    # Clear accumulators
    vpxor   %ymm2, %ymm2, %ymm2      # ymm2 = 0 (sum_A)
    vpxor   %ymm3, %ymm3, %ymm3      # ymm3 = 0 (sum_B)

    xorl  %r13d, %r13d        # j = 0

.Lvec_loop:
    cmpq  %r16, %r13
    jge   .Lvec_done

    # Load x[j..j+3]
    vmovupd (%r8,%r13,8), %ymm4

    # Load A[j..j+3] from r14
    vmovupd (%r14,%r13,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # Load B[j..j+3] from r15
    vmovupd (%r15,%r13,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq  $4, %r13
    jmp   .Lvec_loop

.Lvec_done:
    # Reduce ymm2 to scalar
    vextractf128  $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    movhlps %xmm2, %xmm4
    addpd   %xmm4, %xmm2            # xmm2 = sum_A

    # Reduce ymm3 to scalar
    vextractf128  $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    movhlps %xmm3, %xmm4
    addpd   %xmm4, %xmm3            # xmm3 = sum_B

    # Scalar tail
    movq  %r16, %r13        # j = n_vec
.Lscalar_loop:
    cmpq  %r12, %r13
    jge   .Lscalar_done

    # A element
    movsd   (%r14,%r13,8), %xmm4
    mulsd   (%r8,%r13,8), %xmm4
    addsd   %xmm4, %xmm2

    # B element
    movsd   (%r15,%r13,8), %xmm4
    mulsd   (%r8,%r13,8), %xmm4
    addsd   %xmm4, %xmm3

    incq  %r13
    jmp   .Lscalar_loop

.Lscalar_done:
    # tmp[i] = sum_A (xmm2)
    movsd   %xmm2, (%rcx,%r11,8)

    # y[i] = alpha * sum_A + beta * sum_B
    movsd   %xmm2, %xmm4
    mulsd   %xmm0, %xmm4            # alpha * sum_A

    mulsd   %xmm1, %xmm3            # beta * sum_B
    addsd   %xmm3, %xmm4            # sum

    movsd   %xmm4, (%r9,%r11,8)

    # Advance A and B row pointers
    movq  %r12, %rax
    imulq $8, %rax
    addq  %rax, %r14
    addq  %rax, %r15

    incq  %r11
    jmp   .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size gesummv, .-gesummv
