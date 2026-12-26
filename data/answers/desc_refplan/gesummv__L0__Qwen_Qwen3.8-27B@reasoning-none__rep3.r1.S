    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y, xmm0=alpha, xmm1=beta

    test    rdi, rdi
    jle     .Lret

    mov     r10, rdi              # r10 = n
    mov     r11, rsi              # r11 = A base
    mov     r12, rdx              # r12 = B base
    mov     r13, rcx              # r13 = tmp base
    mov     r14, r8               # r14 = x base
    mov     r15, r9               # r15 = y base

    # n & ~3
    mov     rax, rdi
    and     rax, -4
    mov     rbx, rax              # rbx = n_aligned

    # row stride = n*8
    mov     rcx, rdi
    shl     rcx, 3
    mov     rdx, rcx              # rdx = row_stride

    # i = 0
    xor     rsi, rsi

.Louter:
    # Compute row offsets: A + i*n*8, B + i*n*8
    mov     rax, rsi
    mul     rax, r10              # rax = i*n (unsigned, but n and i are non-negative)
    shl     rax, 3
    lea     rcx, [r11 + rax]      # rcx = A + i*n*8
    lea     rdx, [r12 + rax]      # rdx = B + i*n*8

    # Zero accumulators
    vpxor   ymm0, ymm0, ymm0     # ymm0 = A_sum accumulator
    vpxor   ymm1, ymm1, ymm1     # ymm1 = B_sum accumulator

    # j = 0
    xor     rax, rax

    cmp     rax, rbx
    jae     .Lscalar

.Lvector:
    mov     rcx, rax
    shl     rcx, 3

    vmovupd ymm2, r14 + rcx       # x[j..j+3]
    vmulpd  ymm3, rcx + rcx, ymm2 # A[i*n+j..j+3] * x[j..j+3]
    vaddpd  ymm0, ymm0, ymm3
    vmulpd  ymm3, rcx + rdx, ymm2 # B[i*n+j..j+3] * x[j..j+3]
    vaddpd  ymm1, ymm1, ymm3

    add     rax, 4
    cmp     rax, rbx
    jl      .Lvector

.Lscalar:
    cmp     rax, r10
    jge     .Ldone_row

    mov     rcx, rax
    shl     rcx, 3

    vmovsd  xmm2, rcx + rcx       # A[i*n+j]
    vmovsd  xmm3, rcx + r14       # x[j]
    vmulsd  xmm2, xmm2, xmm3
    vaddsd  ymm0, ymm0, xmm2

    vmovsd  xmm2, rcx + rdx       # B[i*n+j]
    vmulsd  xmm2, xmm2, xmm3
    vaddsd  ymm1, ymm1, xmm2

    inc     rax
    cmp     rax, r10
    jl      .Lscalar

.Ldone_row:
    # ymm0[0] = A_sum, ymm1[0] = B_sum
    # tmp[i] = A_sum
    # y[i] = alpha * A_sum + beta * B_sum

    mov     rax, rsi
    shl     rax, 3

    vmovsd  r13 + rax, ymm0       # tmp[i] = A_sum

    vmulsd  xmm2, ymm0, xmm0      # alpha * A_sum
    vmulsd  xmm3, ymm1, xmm1      # beta * B_sum
    vaddsd  xmm2, xmm2, xmm3

    vmovsd  r15 + rax, xmm2       # y[i] = result

    inc     rsi
    cmp     rsi, r10
    jl      .Louter

.Lret:
    vzeroupper
    ret

    .size gesummv, .-gesummv
