.text
.globl gesummv
.type gesummv, @function

gesummv:
    movq    %rdi, %rax            # rax = n
    andq    $-4, %rax             # rax = n & -4 (vector loop limit)
    xorq    %r10, %r10            # r10 = row index i = 0
    # rdi still holds n (used for row stride and loop bound)
    # rsi = current row of A, rdx = current row of B
    # rcx = tmp base, r8 = x base, r9 = y base
    # xmm0 = alpha, xmm1 = beta

.row_loop:
    cmpq    %rdi, %r10
    jge     .done

    vxorpd  %ymm2, %ymm2, %ymm2   # clear A accumulator
    vxorpd  %ymm3, %ymm3, %ymm3   # clear B accumulator
    xorq    %r11, %r11            # r11 = column index j = 0

.vector_loop:
    cmpq    %rax, %r11
    jge     .reduce_accumulators

    vmovupd (%r8, %r11, 8), %ymm4      # load x[j..j+3]
    vmovupd (%rsi, %r11, 8), %ymm5     # load A row[j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5        # A * x
    vaddpd  %ymm5, %ymm2, %ymm2        # accumulate A
    vmovupd (%rdx, %r11, 8), %ymm5     # load B row[j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5        # B * x
    vaddpd  %ymm5, %ymm3, %ymm3        # accumulate B

    addq    $4, %r11
    jmp     .vector_loop

.reduce_accumulators:
    # Reduce ymm2 (A) to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    # Reduce ymm3 (B) to scalar in xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

.scalar_loop:
    cmpq    %rdi, %r11
    jge     .store_results

    vmovsd  (%r8, %r11, 8), %xmm4      # x[j]
    vmovsd  (%rsi, %r11, 8), %xmm5     # A[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2        # A-sum
    vmovsd  (%rdx, %r11, 8), %xmm5     # B[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3        # B-sum

    incq    %r11
    jmp     .scalar_loop

.store_results:
    vmovsd  %xmm2, (%rcx, %r10, 8)     # tmp[i] = A-sum
    vmulsd  %xmm2, %xmm0, %xmm4        # alpha * A-sum
    vmulsd  %xmm3, %xmm1, %xmm5        # beta * B-sum
    vaddsd  %xmm5, %xmm4, %xmm4        # y[i]
    vmovsd  %xmm4, (%r9, %r10, 8)

    lea     (%rsi, %rdi, 8), %rsi      # advance A row pointer by n doubles
    lea     (%rdx, %rdi, 8), %rdx      # advance B row pointer by n doubles
    incq    %r10
    jmp     .row_loop

.done:
    vzeroupper
    ret

.size gesummv, .-gesummv
