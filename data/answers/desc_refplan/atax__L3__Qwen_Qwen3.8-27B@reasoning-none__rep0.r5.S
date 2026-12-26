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

    # r10 = column index j
    # r11 = n & ~3 (vector part length in elements)
    # rdx = current row of A pointer
    # r9  = tmp pointer
    # r8  = y pointer

    # r11 = n & ~3
    mov    r11, rsi
    and    r11, -4

    # ------------------------------------------------------------------
    # Clear y: vector part then scalar remainder
    # ------------------------------------------------------------------
    vpxor  ymm0, ymm0, ymm0

    # Vector clear
    mov    r10, $0
    test   r11, r11
    jle    1f
2:
    lea    rax, [r8 + r10*8]
    vmovupd ymmword ptr [rax], ymm0
    add    r10, $4
    cmp    r10, r11
    jl     2b
1:
    # Scalar clear
    lea    rax, [r8 + r10*8]
    lea    rbx, [r8 + rsi*8]
    cmp    r10, rsi
    jge    3f
4:
    vmovsd  xmmword ptr [rax], xmm0
    add    rax, $8
    cmp    rax, rbx
    jb     4b
3:

    # ------------------------------------------------------------------
    # Main loop over m rows
    # ------------------------------------------------------------------
    test   rdi, rdi
    jle    .Ldone

.Lrow:
    # (a) s = dot(A[i], x)
    vpxor  ymm0, ymm0, ymm0
    mov    rax, rdx          # A[i] pointer
    mov    rbx, rcx          # x pointer
    lea    rcx, [rdx + r11*8]

    # Vector dot
    test   r11, r11
    jle    5f
6:
    vmovupd ymm1, ymmword ptr [rax]
    vmovupd ymm2, ymmword ptr [rbx]
    vmulpd  ymm3, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm3
    add    rax, $32
    add    rbx, $32
    cmp    rax, rcx
    jl     6b
5:

    # Reduce ymm0 -> xmm0
    vextractf128 xmm1, ymm0, 1
    vaddpd   xmm0, xmm0, xmm1
    vmovshdup xmm2, xmm0
    vaddpd   xmm0, xmm0, xmm2

    # Scalar dot
    lea    rcx, [rdx + rsi*8]
    cmp    rax, rcx
    jge    7f
8:
    vmulsd  xmm3, xmm0, xmmword ptr [rbx]
    vaddsd  xmm0, xmm0, xmm3
    add    rax, $8
    add    rbx, $8
    cmp    rax, rcx
    jb     8b
7:

    # (b) Store s to tmp[i]
    vmovsd  xmmword ptr [r9], xmm0

    # (c) y[j] += A[i][j] * s
    vbroadcastsd ymm3, xmmword ptr [r9]

    # Vector update
    mov    rax, rdx
    mov    rbx, r8
    lea    rcx, [rdx + r11*8]
    test   r11, r11
    jle    9f
10:
    vmovupd ymm1, ymmword ptr [rax]
    vmulpd  ymm4, ymm1, ymm3
    vmovupd ymm2, ymmword ptr [rbx]
    vaddpd  ymm5, ymm2, ymm4
    vmovupd ymmword ptr [rbx], ymm5
    add    rax, $32
    add    rbx, $32
    cmp    rax, rcx
    jl     10b
9:

    # Scalar update
    lea    rcx, [rdx + rsi*8]
    cmp    rax, rcx
    jge    11f
12:
    vmulsd  xmm4, xmmword ptr [rax], xmm0
    vaddsd  xmm5, xmmword ptr [rbx], xmm4
    vmovsd  xmmword ptr [rbx], xmm5
    add    rax, $8
    add    rbx, $8
    cmp    rax, rcx
    jb     12b
11:

    # (d) Advance
    lea    rdx, [rdx + rsi*8]
    add    r9, $8
    dec    rdi
    jnz    .Lrow

.Ldone:
    vzeroupper
    ret

    .size atax, .-atax
