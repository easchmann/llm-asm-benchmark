.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp (unused)
    # r8  = x
    # r9  = y

    # Compute stride = n * 8
    mov     r10, rdi
    shl     r10, 3              # r10 = stride in bytes

    # Outer loop counter
    mov     r11, rdi            # r11 = n

    # Pointers to current rows and output element are in rsi, rdx, r9.
    # They will be updated each iteration.

outer_loop:
    # Zero vector accumulators for dot products
    vxorpd  ymm2, ymm2, ymm2    # dotA
    vxorpd  ymm3, ymm3, ymm3    # dotB

    # Vectorized inner loop (4 doubles per iteration)
    mov     rcx, rdi
    shr     rcx, 2              # rcx = n / 4
    xor     rax, rax            # rax = byte offset = 0
    test    rcx, rcx
    jz      vector_done

vector_loop:
    vmovupd ymm4, [r8  + rax]   # load 4 x
    vmovupd ymm5, [rsi + rax]   # load 4 A
    vmovupd ymm6, [rdx + rax]   # load 4 B

    vmulpd  ymm5, ymm5, ymm4    # A * x
    vmulpd  ymm6, ymm6, ymm4    # B * x
    vaddpd  ymm2, ymm2, ymm5    # dotA +=
    vaddpd  ymm3, ymm3, ymm6    # dotB +=

    add     rax, 32             # advance by 4*8 bytes
    dec     rcx
    jnz     vector_loop

vector_done:
    # Horizontal sum of ymm2 -> xmm2 (dotA)
    vextractf128 xmm4, ymm2, 1
    vaddpd  xmm2, xmm2, xmm4
    vhaddpd xmm2, xmm2, xmm2    # xmm2[0] = sum of 4 partials

    # Horizontal sum of ymm3 -> xmm3 (dotB)
    vextractf128 xmm4, ymm3, 1
    vaddpd  xmm3, xmm3, xmm4
    vhaddpd xmm3, xmm3, xmm3

    # Scalar remainder loop (n % 4 elements)
    mov     rcx, rdi
    and     rcx, 3              # rcx = n % 4
    jz      remainder_done

scalar_loop:
    vmovsd  xmm4, [r8  + rax]   # x[j]
    vmovsd  xmm5, [rsi + rax]   # A[i][j]
    vmulsd  xmm5, xmm5, xmm4    # A*x
    vaddsd  xmm2, xmm2, xmm5    # dotA +=

    vmovsd  xmm5, [rdx + rax]   # B[i][j]
    vmulsd  xmm5, xmm5, xmm4    # B*x
    vaddsd  xmm3, xmm3, xmm5    # dotB +=

    add     rax, 8
    dec     rcx
    jnz     scalar_loop

remainder_done:
    # y[i] = alpha*dotA + beta*dotB
    vmulsd  xmm2, xmm2, xmm0    # alpha * dotA
    vmulsd  xmm3, xmm3, xmm1    # beta * dotB
    vaddsd  xmm2, xmm2, xmm3
    vmovsd  [r9], xmm2          # store result

    # Advance to next row
    add     rsi, r10            # A += stride
    add     rdx, r10            # B += stride
    add     r9, 8               # y += 8

    dec     r11
    jnz     outer_loop

    ret

.size gesummv, .-gesummv
