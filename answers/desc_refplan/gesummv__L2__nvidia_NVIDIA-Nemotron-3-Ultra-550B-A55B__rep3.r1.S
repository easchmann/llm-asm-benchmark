.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    mov %rdi, %rax          # rax = n
    and $-4, %rax           # rax = n & -4 (vector loop limit)

    xor %r10, %r10          # r10 = row index i = 0

.row_loop:
    cmp %rdi, %r10
    jge .done               # if i >= n, exit

    # Clear vector accumulators for A and B
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    # Clear scalar accumulators for remainder
    vxorpd %xmm6, %xmm6, %xmm6
    vxorpd %xmm7, %xmm7, %xmm7

    xor %r11, %r11          # r11 = column index j = 0
    test %rax, %rax
    jz .scalar_loop         # skip vector loop if rax == 0

.vec_loop:
    # Load 4 elements of x
    vmovupd (%r8, %r11, 8), %ymm4

    # Load 4 elements of A row, multiply-accumulate into ymm2
    vmovupd (%rsi, %r11, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # Load 4 elements of B row, multiply-accumulate into ymm3
    vmovupd (%rdx, %r11, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    add $4, %r11
    cmp %rax, %r11
    jl .vec_loop

.scalar_loop:
    cmp %rdi, %r11
    jge .reduce             # if j >= n, done with this row

    # Scalar remainder for A
    vmovsd (%r8, %r11, 8), %xmm4
    vmovsd (%rsi, %r11, 8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vaddsd %xmm5, %xmm6, %xmm6

    # Scalar remainder for B
    vmovsd (%rdx, %r11, 8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vaddsd %xmm5, %xmm7, %xmm7

    inc %r11
    jmp .scalar_loop

.reduce:
    # Reduce ymm2 (A vector sum) to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    # Reduce ymm3 (B vector sum) to scalar in xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

    # Add scalar remainders
    vaddsd %xmm6, %xmm2, %xmm2
    vaddsd %xmm7, %xmm3, %xmm3

    # Store A*x into tmp[i]
    vmovsd %xmm2, (%rcx, %r10, 8)

    # y[i] = alpha * (A*x)[i] + beta * (B*x)[i]
    vmulsd %xmm0, %xmm2, %xmm2    # alpha * A_sum
    vmulsd %xmm1, %xmm3, %xmm3    # beta * B_sum
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r9, %r10, 8)

    # Advance row pointers by n*8 bytes
    lea (%rsi, %rdi, 8), %rsi
    lea (%rdx, %rdi, 8), %rdx

    inc %r10
    jmp .row_loop

.done:
    vzeroupper
    ret

.size gesummv, .-gesummv
