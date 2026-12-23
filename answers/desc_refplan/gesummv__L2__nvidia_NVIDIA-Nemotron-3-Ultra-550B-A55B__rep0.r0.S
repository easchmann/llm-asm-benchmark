.globl gesummv
.type gesummv, @function
gesummv:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    mov     rax, rdi                # rax = n
    and     rax, -4                 # rax = n & -4 (multiple of 4)
    xor     r10, r10                # i = 0

.outer_loop:
    cmp     r10, rdi
    jge     .done

    vxorpd  ymm2, ymm2, ymm2        # clear A accumulator
    vxorpd  ymm3, ymm3, ymm3        # clear B accumulator

    xor     r11, r11                # j = 0

.inner_vector:
    cmp     r11, rax
    jge     .inner_scalar

    vmovupd ymm4, [r8 + r11*8]      # load 4 elements of x
    vmovupd ymm5, [rsi + r11*8]     # load 4 elements of A row
    vmulpd  ymm5, ymm5, ymm4
    vaddpd  ymm2, ymm2, ymm5        # accumulate A

    vmovupd ymm5, [rdx + r11*8]     # load 4 elements of B row
    vmulpd  ymm5, ymm5, ymm4
    vaddpd  ymm3, ymm3, ymm5        # accumulate B

    add     r11, 4
    jmp     .inner_vector

.inner_scalar:
.scalar_loop:
    cmp     r11, rdi
    jge     .reduce

    vmovsd  xmm4, [r8 + r11*8]      # x[j]
    vmovsd  xmm5, [rsi + r11*8]     # A[i][j]
    vmulsd  xmm5, xmm5, xmm4
    vaddsd  xmm2, xmm2, xmm5        # scalar accumulate A (low lane of ymm2)

    vmovsd  xmm5, [rdx + r11*8]     # B[i][j]
    vmulsd  xmm5, xmm5, xmm4
    vaddsd  xmm3, xmm3, xmm5        # scalar accumulate B (low lane of ymm3)

    inc     r11
    jmp     .scalar_loop

.reduce:
    # Horizontal reduction of ymm2 (A sum)
    vextractf128 xmm4, ymm2, 1
    vaddpd  xmm2, xmm2, xmm4
    vhaddpd xmm2, xmm2, xmm2        # xmm2[0] = total A sum

    # Horizontal reduction of ymm3 (B sum)
    vextractf128 xmm4, ymm3, 1
    vaddpd  xmm3, xmm3, xmm4
    vhaddpd xmm3, xmm3, xmm3        # xmm3[0] = total B sum

    # tmp[i] = A sum
    vmovsd  [rcx + r10*8], xmm2

    # y[i] = alpha * A_sum + beta * B_sum
    vmulsd  xmm4, xmm0, xmm2        # alpha * A_sum
    vmulsd  xmm5, xmm1, xmm3        # beta * B_sum
    vaddsd  xmm4, xmm4, xmm5
    vmovsd  [r9 + r10*8], xmm4

    # Advance to next row
    lea     rsi, [rsi + rdi*8]      # A += n*8
    lea     rdx, [rdx + rdi*8]      # B += n*8

    inc     r10
    jmp     .outer_loop

.done:
    vzeroupper
    ret
.size gesummv, .-gesummv
