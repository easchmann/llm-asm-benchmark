.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # Registers on entry (System V AMD64):
    #   %rdi = n
    #   %xmm0 = alpha
    #   %xmm1 = beta
    #   %rsi = A
    #   %rdx = B
    #   %rcx = tmp
    #   %r8  = x
    #   %r9  = y

    # Compute n_aligned = n & -4 (multiple of 4)
    mov %rdi, %rax
    and $-4, %rax

    # Outer loop index i = 0
    xor %r10, %r10

.Louter:
    cmp %rdi, %r10
    jae .Lend_outer

    # Clear vector accumulators for A and B dot products
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    # Vectorized inner loop: j from 0 to n_aligned-1, step 4
    xor %r11, %r11
    test %rax, %rax
    je .Lscalar_loop

.Lvector_loop:
    # Load 4 elements of x
    vmovupd (%r8, %r11, 8), %ymm4

    # A row * x
    vmovupd (%rsi, %r11, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # B row * x
    vmovupd (%rdx, %r11, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    add $4, %r11
    cmp %rax, %r11
    jne .Lvector_loop

.Lscalar_loop:
    # Reduce ymm2 (A sum) to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm2, %xmm4, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    # Reduce ymm3 (B sum) to scalar in xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm3, %xmm4, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

    # Scalar remainder loop: j from n_aligned to n-1
    cmp %rdi, %r11
    jae .Lstore_results

.Lscalar_loop_body:
    movsd (%r8, %r11, 8), %xmm4          # x[j]
    movsd (%rsi, %r11, 8), %xmm5         # A[i][j]
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2                   # accumulate A sum

    movsd (%rdx, %r11, 8), %xmm5         # B[i][j]
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3                   # accumulate B sum

    inc %r11
    cmp %rdi, %r11
    jne .Lscalar_loop_body

.Lstore_results:
    # tmp[i] = A_sum
    movsd %xmm2, (%rcx, %r10, 8)

    # y[i] = alpha * A_sum + beta * B_sum
    vmulsd %xmm0, %xmm2, %xmm4            # alpha * A_sum
    vmulsd %xmm1, %xmm3, %xmm5            # beta * B_sum
    vaddsd %xmm4, %xmm5, %xmm4
    movsd %xmm4, (%r9, %r10, 8)

    # Advance row pointers by 8*n bytes (n in %rdi)
    lea (%rsi, %rdi, 8), %rsi
    lea (%rdx, %rdi, 8), %rdx

    inc %r10
    jmp .Louter

.Lend_outer:
    vzeroupper
    ret

.size gesummv, .-gesummv
