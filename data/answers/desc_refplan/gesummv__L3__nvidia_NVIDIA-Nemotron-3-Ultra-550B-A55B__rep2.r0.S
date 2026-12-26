.text
.globl gesummv
.type gesummv, @function

gesummv:
    mov     rax, rdi            # rax = n
    and     rax, -4             # rax = n & -4 (vector loop limit)
    xor     r10, r10            # r10 = row index i = 0
    # rdi still holds n (used for row stride and loop bound)
    # rsi = current row of A, rdx = current row of B
    # rcx = tmp base, r8 = x base, r9 = y base
    # xmm0 = alpha, xmm1 = beta

.row_loop:
    cmp     r10, rdi
    jge     .done

    vxorpd  ymm2, ymm2, ymm2    # clear A accumulator
    vxorpd  ymm3, ymm3, ymm3    # clear B accumulator
    xor     r11, r11            # r11 = column index j = 0

.vector_loop:
    cmp     r11, rax
    jge     .reduce_accumulators

    vmovupd ymm4, [r8 + r11*8]      # load x[j..j+3]
    vmovupd ymm5, [rsi + r11*8]     # load A row[j..j+3]
    vmulpd  ymm5, ymm5, ymm4        # A * x
    vaddpd  ymm2, ymm2, ymm5        # accumulate A
    vmovupd ymm5, [rdx + r11*8]     # load B row[j..j+3]
    vmulpd  ymm5, ymm5, ymm4        # B * x
    vaddpd  ymm3, ymm3, ymm5        # accumulate B

    add     r11, 4
    jmp     .vector_loop

.reduce_accumulators:
    # Reduce ymm2 (A) to scalar in xmm2
    vextractf128 xmm4, ymm2, 1
    vaddpd  xmm2, xmm2, xmm4
    vhaddpd xmm2, xmm2, xmm2
    # Reduce ymm3 (B) to scalar in xmm3
    vextractf128 xmm4, ymm3, 1
    vaddpd  xmm3, xmm3, xmm4
    vhaddpd xmm3, xmm3, xmm3

.scalar_loop:
    cmp     r11, rdi
    jge     .store_results

    vmovsd  xmm4, [r8 + r11*8]      # x[j]
    vmovsd  xmm5, [rsi + r11*8]     # A[i][j]
    vmulsd  xmm5, xmm5, xmm4
    vaddsd  xmm2, xmm2, xmm5        # A-sum
    vmovsd  xmm5, [rdx + r11*8]     # B[i][j]
    vmulsd  xmm5, xmm5, xmm4
    vaddsd  xmm3, xmm3, xmm5        # B-sum

    inc     r11
    jmp     .scalar_loop

.store_results:
    vmovsd  [rcx + r10*8], xmm2     # tmp[i] = A-sum
    vmulsd  xmm4, xmm0, xmm2        # alpha * A-sum
    vmulsd  xmm5, xmm1, xmm3        # beta * B-sum
    vaddsd  xmm4, xmm4, xmm5        # y[i]
    vmovsd  [r9 + r10*8], xmm4

    lea     rsi, [rsi + rdi*8]      # advance A row pointer by n doubles
    lea     rdx, [rdx + rdi*8]      # advance B row pointer by n doubles
    inc     r10
    jmp     .row_loop

.done:
    vzeroupper
    ret

.size gesummv, .-gesummv
