    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y, xmm0=alpha, xmm1=beta
    # Save callee-saved registers we'll use
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    mov     rbp, rsp

    test    rdi, rdi
    jle     .Lret

    mov     r12, rdi              # r12 = n
    mov     r13, rsi              # r13 = A base
    mov     r14, rdx              # r14 = B base
    mov     r15, rcx              # r15 = tmp base
    mov     rbx, r8               # rbx = x base
    mov     r11, r9               # r11 = y base

    # n & ~3
    mov     rax, rdi
    and     rax, -4
    mov     r10, rax              # r10 = n_aligned

    # row stride = n*8
    mov     rcx, rdi
    shl     rcx, 3
    mov     rdx, rcx              # rdx = row_stride

    # i = 0
    xor     rsi, rsi

.Louter:
    # Compute row offsets: A + i*n*8, B + i*n*8
    mov     rax, rsi
    mul     rax, r12              # rax = i*n (unsigned, but n and i are non-negative)
    shl     rax, 3
    lea     rcx, [r13 + rax]      # rcx = A + i*n*8
    lea     rdx, [r14 + rax]      # rdx = B + i*n*8

    # Zero accumulators
    vpxor   ymm0, ymm0, ymm0     # ymm0 = A_sum accumulator
    vpxor   ymm1, ymm1, ymm1     # ymm1 = B_sum accumulator

    # j = 0
    xor     rax, rax

    cmp     rax, r10
    jae     .Lscalar

.Lvector:
    mov     rcx, rax
    shl     rcx, 3

    vmovupd ymm2, [rbx + rcx]     # x[j..j+3]
    vmulpd  ymm3, [rcx + rcx], ymm2 # A[i*n+j..j+3] * x[j..j+3]
    vaddpd  ymm0, ymm0, ymm3
    vmulpd  ymm3, [rcx + rdx], ymm2 # B[i*n+j..j+3] * x[j..j+3]
    vaddpd  ymm1, ymm1, ymm3

    add     rax, 4
    cmp     rax, r10
    jl      .Lvector

.Lscalar:
    cmp     rax, r12
    jge     .Ldone_row

    mov     rcx, rax
    shl     rcx, 3

    vmovsd  xmm2, [rcx + rcx]     # A[i*n+j]
    vmovsd  xmm3, [rbx + rcx]     # x[j]
    vmulsd  xmm2, xmm2, xmm3
    vaddsd  ymm0, ymm0, xmm2

    vmovsd  xmm2, [rcx + rdx]     # B[i*n+j]
    vmulsd  xmm2, xmm2, xmm3
    vaddsd  ymm1, ymm1, xmm2

    inc     rax
    cmp     rax, r12
    jl      .Lscalar

.Ldone_row:
    # Reduce ymm0 to scalar
    vextractf128 xmm2, ymm0, 0   # lower 128
    vextractf128 xmm3, ymm0, 1   # upper 128
    vaddpd xmm2, xmm2, xmm3      # element-wise sum
    # Now xmm2[0] = ymm0[0] + ymm0[2], xmm2[1] = ymm0[1] + ymm0[3]
    # Add these two:
    vmovlhps xmm3, xmm2, xmm2    # xmm3 = [xmm2[1], xmm2[0], xmm2[1], xmm2[0]]
    vaddpd xmm2, xmm2, xmm3      # Now xmm2[0] = xmm2[0]+xmm2[1] (the total sum)
    vextractf128 xmm3, xmm2, 0   # Get the scalar sum

    # Similarly for ymm1:
    vextractf128 xmm4, ymm1, 0
    vextractf128 xmm5, ymm1, 1
    vaddpd xmm4, xmm4, xmm5
    vmovlhps xmm5, xmm4, xmm4
    vaddpd xmm4, xmm4, xmm5
    vextractf128 xmm5, xmm4, 0

    # Now xmm3 = A_sum, xmm5 = B_sum
    mov     rax, rsi
    shl     rax, 3

    vmovsd  [r15 + rax], xmm3     # tmp[i] = A_sum

    vmulsd  xmm4, xmm3, xmm0      # alpha * A_sum
    vmulsd  xmm5, xmm5, xmm1      # beta * B_sum
    vaddsd  xmm4, xmm4, xmm5

    vmovsd  [r11 + rax], xmm4     # y[i] = result

    inc     rsi
    cmp     rsi, r12
    jl      .Louter

.Lret:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    vzeroupper
    ret

    .size gesummv, .-gesummv
