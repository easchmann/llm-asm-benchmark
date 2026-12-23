    .text
    .globl atax
    .type atax, @function

atax:
    # System V AMD64 ABI arguments:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp

    # Save callee-saved registers we will use: r12, r13
    push r12
    push r13

    # r12 = n & ~3 (vector part length in elements)
    # r13 = x base pointer (saved for reuse each row)
    mov    r12, rsi
    and    r12, -4
    mov    r13, rcx   # save x base

    # ------------------------------------------------------------------
    # Clear y: vector part then scalar remainder
    # ------------------------------------------------------------------
    vpxor  ymm0, ymm0, ymm0

    # Vector clear
    mov    r11, r8
    lea    r10, [r8 + r12*8]
    cmp    r11, r10
    jae    1f
2:
    vmovupd ymmword ptr [r11], ymm0
    add    r11, $32
    cmp    r11, r10
    jl     2b
1:
    # Scalar clear
    lea    r10, [r8 + rsi*8]
    cmp    r11, r10
    jae    3f
4:
    vmovsd  xmmword ptr [r11], xmm0
    add    r11, $8
    cmp    r11, r10
    jl     4b
3:

    # ------------------------------------------------------------------
    # Main loop over m rows
    # ------------------------------------------------------------------
    test   rdi, rdi
    jle    .Ldone

.Lrow:
    # (a) s = dot(A[i], x)
    vpxor  ymm0, ymm0, ymm0
    mov    r11, rdx          # A[i] pointer
    mov    rax, r13          # x pointer (from saved base)
    lea    r10, [rdx + r12*8]

    # Vector dot
    cmp    r11, r10
    jae    5f
6:
    vmovupd ymm1, ymmword ptr [r11]
    vmovupd ymm2, ymmword ptr [rax]
    vmulpd  ymm3, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm3
    add    r11, $32
    add    rax, $32
    cmp    r11, r10
    jl     6b
5:

    # Reduce ymm0 -> xmm0
    vextractf128 xmm1, ymm0, 1
    vaddpd   xmm0, xmm0, xmm1
    vmovshdup xmm2, xmm0
    vaddpd   xmm0, xmm0, xmm2

    # Scalar dot
    lea    r10, [rdx + rsi*8]
    cmp    r11, r10
    jae    7f
8:
    vmulsd  xmm3, xmm0, xmmword ptr [rax]
    vaddsd  xmm0, xmm0, xmm3
    add    r11, $8
    add    rax, $8
    cmp    r11, r10
    jl     8b
7:

    # (b) Store s to tmp[i]
    vmovsd  xmmword ptr [r9], xmm0

    # (c) y[j] += A[i][j] * s
    vbroadcastsd ymm3, xmmword ptr [r9]

    # Vector update
    mov    r11, rdx
    lea    r10, [rdx + r12*8]
    mov    rax, r8
    cmp    r11, r10
    jae    9f
10:
    vmovupd ymm1, ymmword ptr [r11]
    vmulpd  ymm4, ymm1, ymm3
    vmovupd ymm2, ymmword ptr [rax]
    vaddpd  ymm5, ymm2, ymm4
    vmovupd ymmword ptr [rax], ymm5
    add    r11, $32
    add    rax, $32
    cmp    r11, r10
    jl     10b
9:

    # Scalar update
    lea    r10, [rdx + rsi*8]
    cmp    r11, r10
    jae    11f
12:
    vmulsd  xmm4, xmmword ptr [r11], xmm0
    vaddsd  xmm5, xmmword ptr [rax], xmm4
    vmovsd  xmmword ptr [rax], xmm5
    add    r11, $8
    add    rax, $8
    cmp    r11, r10
    jl     12b
11:

    # (d) Advance
    lea    rdx, [rdx + rsi*8]
    add    r9, $8
    dec    rdi
    jnz    .Lrow

.Ldone:
    pop    r13
    pop    r12
    vzeroupper
    ret

    .size atax, .-atax
