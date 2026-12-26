.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    xor     %r10, %r10          # i = 0
    mov     %rdi, %rax
    and     $-4, %rax           # rax = n & -4 (vector loop limit)

.row_loop:
    cmp     %r10, %rdi
    jae     .done               # if i >= n, exit

    vxorpd  %ymm2, %ymm2, %ymm2 # clear A accumulator
    vxorpd  %ymm3, %ymm3, %ymm3 # clear B accumulator

    xor     %r11, %r11          # j = 0
    cmp     %rax, %r11
    jae     .vector_done        # skip vector loop if rax == 0

.vector_loop:
    vmovupd (%r8,%r11,8), %ymm4          # load x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm5         # load A[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5          # ymm5 = A * x
    vaddpd  %ymm5, %ymm2, %ymm2          # accumulate A

    vmovupd (%rdx,%r11,8), %ymm5         # load B[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5          # ymm5 = B * x
    vaddpd  %ymm5, %ymm3, %ymm3          # accumulate B

    add     $4, %r11
    cmp     %rax, %r11
    jb      .vector_loop

.vector_done:
    # Reduce ymm2 (A) to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vmovhlps %xmm2, %xmm4      # move high 64 bits to low 64 bits of xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Reduce ymm3 (B) to scalar in xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vmovhlps %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    # Scalar loop for remaining columns (j from rax to n-1)
.scalar_loop:
    cmp     %r11, %rdi
    jae     .scalar_done        # if j >= n, done

    vmovsd  (%r8,%r11,8), %xmm4          # x[j]
    vmovsd  (%rsi,%r11,8), %xmm5         # A[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2          # accumulate A

    vmovsd  (%rdx,%r11,8), %xmm5         # B[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3          # accumulate B

    add     $1, %r11
    jmp     .scalar_loop

.scalar_done:
    # tmp[i] = A_sum
    vmovsd  %xmm2, (%rcx,%r10,8)

    # y[i] = alpha * A_sum + beta * B_sum
    vmulsd  %xmm0, %xmm2, %xmm4          # alpha * A_sum
    vmulsd  %xmm1, %xmm3, %xmm5          # beta * B_sum
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r10,8)          # store y[i]

    # Advance row pointers: A += 8*n, B += 8*n
    lea     (%rsi,%rdi,8), %rsi
    lea     (%rdx,%rdi,8), %rdx

    inc     %r10
    jmp     .row_loop

.done:
    vzeroupper
    ret

.size gesummv, .-gesummv
