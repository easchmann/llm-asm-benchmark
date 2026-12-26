.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    mov %rdi, %rax           # rax = n
    and $-4, %rax            # rax = n_vec = n & -4 (multiple of 4)
    xor %r10, %r10           # r10 = row index i = 0

.row_loop:
    vxorpd %ymm2, %ymm2, %ymm2   # clear A-row accumulator
    vxorpd %ymm3, %ymm3, %ymm3   # clear B-row accumulator
    xor %r11, %r11               # r11 = column index j = 0

    cmp %rax, %r11
    jge .Lscalar_loop            # skip vector loop if n_vec == 0

.Lvec_loop:
    # Load 4 elements of x
    vmovupd (%r8, %r11, 8), %ymm4
    # Load 4 elements of A row, multiply-add
    vmovupd (%rsi, %r11, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2
    # Load 4 elements of B row, multiply-add
    vmovupd (%rdx, %r11, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    add $4, %r11
    cmp %rax, %r11
    jl .Lvec_loop

.Lscalar_loop:
    # Horizontal reduction of ymm2 (sum_A) -> xmm2[0]
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    # Horizontal reduction of ymm3 (sum_B) -> xmm3[0]
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

    # Scalar remainder loop: j from n_vec (rax) to n-1 (rdi)
    cmp %rdi, %rax
    jge .Lstore_results

.Lscalar_loop_body:
    vmovsd (%r8, %rax, 8), %xmm4           # x[j]
    vmovsd (%rsi, %rax, 8), %xmm5          # A[i][j]
    vmulsd %xmm4, %xmm5, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2
    vmovsd (%rdx, %rax, 8), %xmm5          # B[i][j]
    vmulsd %xmm4, %xmm5, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3
    inc %rax
    cmp %rdi, %rax
    jl .Lscalar_loop_body

.Lstore_results:
    # tmp[i] = sum_A
    vmovsd %xmm2, (%rcx, %r10, 8)
    # y[i] = alpha * sum_A + beta * sum_B
    vmulsd %xmm0, %xmm2, %xmm4             # alpha * sum_A
    vmulsd %xmm1, %xmm3, %xmm5             # beta * sum_B
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r9, %r10, 8)

    # Advance to next row: A += n*8, B += n*8
    lea (%rsi, %rdi, 8), %rsi
    lea (%rdx, %rdi, 8), %rdx
    inc %r10
    cmp %rdi, %r10
    jl .row_loop

    vzeroupper
    ret
.size gesummv, .-gesummv
