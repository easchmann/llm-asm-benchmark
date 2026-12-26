.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # Registers on entry (System V AMD64):
    #   rdi = n
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rsi = A
    #   rdx = B
    #   rcx = tmp
    #   r8  = x
    #   r9  = y

    # Compute n_aligned = n & -4 (multiple of 4)
    mov     rax, rdi
    and     rax, -4

    # Outer loop index i = 0
    xor     r10, r10

.Louter:
    cmp     r10, rdi
    jae     .Lend_outer

    # Clear vector accumulators for A and B dot products
    vxorpd  ymm2, ymm2, ymm2
    vxorpd  ymm3, ymm3, ymm3

    # Vectorized inner loop: j from 0 to n_aligned-1, step 4
    xor     r11, r11
    test    rax, rax
    je      .Lscalar_loop

.Lvector_loop:
    # Load 4 elements of x
    vmovupd ymm4, [r8 + r11*8]

    # A row * x
    vmovupd ymm5, [rsi + r11*8]
    vmulpd  ymm5, ymm5, ymm4
    vaddpd  ymm2, ymm2, ymm5

    # B row * x
    vmovupd ymm5, [rdx + r11*8]
    vmulpd  ymm5, ymm5, ymm4
    vaddpd  ymm3, ymm3, ymm5

    add     r11, 4
    cmp     r11, rax
    jne     .Lvector_loop

.Lscalar_loop:
    # Reduce ymm2 (A sum) to scalar in xmm2
    vextractf128 xmm4, ymm2, 1
    vaddpd       xmm2, xmm2, xmm4
    vhaddpd      xmm2, xmm2, xmm2

    # Reduce ymm3 (B sum) to scalar in xmm3
    vextractf128 xmm4, ymm3, 1
    vaddpd       xmm3, xmm3, xmm4
    vhaddpd      xmm3, xmm3, xmm3

    # Scalar remainder loop: j from n_aligned to n-1
    cmp     r11, rdi
    jae     .Lstore_results

.Lscalar_loop_body:
    movsd   xmm4, [r8 + r11*8]          # x[j]
    movsd   xmm5, [rsi + r11*8]         # A[i][j]
    mulsd   xmm5, xmm4
    addsd   xmm2, xmm5                  # accumulate A sum

    movsd   xmm5, [rdx + r11*8]         # B[i][j]
    mulsd   xmm5, xmm4
    addsd   xmm3, xmm5                  # accumulate B sum

    inc     r11
    cmp     r11, rdi
    jne     .Lscalar_loop_body

.Lstore_results:
    # tmp[i] = A_sum
    movsd   [rcx + r10*8], xmm2

    # y[i] = alpha * A_sum + beta * B_sum
    vmulsd  xmm4, xmm0, xmm2            # alpha * A_sum
    vmulsd  xmm5, xmm1, xmm3            # beta * B_sum
    vaddsd  xmm4, xmm4, xmm5
    movsd   [r9 + r10*8], xmm4

    # Advance row pointers by 8*n bytes (n in rdi)
    lea     rsi, [rsi + rdi*8]
    lea     rdx, [rdx + rdi*8]

    inc     r10
    jmp     .Louter

.Lend_outer:
    vzeroupper
    ret

.size gesummv, .-gesummv
