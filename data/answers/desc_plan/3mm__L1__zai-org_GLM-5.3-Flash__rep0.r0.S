# mm3 -- three chained dense matrix products.
#
#   E (ni x nj) = A (ni x nk) * B (nk x nj)
#   F (nj x nl) = C (nj x nm) * D (nm x nl)
#   G (ni x nl) = E (ni x nj) * F (nj x nl)
#
# All matrices row-major.  Kernel: for each output row, march the output
# columns in 4-wide YMM blocks; the reduction runs over k with the 4 output
# accumulators in registers, broadcasting A/C/E[i][k] and multiplying it
# with a 4-wide row segment of B/D/F.  A scalar tail handles 1-3 leftover
# output columns.  Only AVX (+SSE2 scalar moves) is used; no FMA.
    .text
    .globl mm3
    .type mm3, @function
mm3:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r9                  # spill E pointer (register arg) to the stack

    mov    %rdi, %rbx           # rbx = ni
    mov    %rsi, %r12           # r12 = nj
    mov    %rdx, %r13           # r13 = nk
    mov    %rcx, %r14           # r14 = nl
    mov    %r8,  %r15           # r15 = nm

# ------------------------- Phase 1: E = A * B -------------------------
# A: ni x nk (stride nk*8), B: nk x nj (stride nj*8), E: ni x nj (stride nj*8)
    mov    %r13, %r10
    shl    $3, %r10             # r10 = strideA = nk*8
    mov    %r12, %rsi
    shl    $3, %rsi             # rsi = strideB = strideE = nj*8
    mov    16(%rbp), %rdi       # rdi = A (row base)
    mov    (%rsp), %rcx         # rcx = E (row base)
    xor    %eax, %eax           # i = 0
1:
    mov    %r12, %r11
    and    $-4, %r11
    shl    $3, %r11             # r11 = bytes of full vector columns (nj & ~3)*8
    xor    %edx, %edx           # rj  = 0 (byte column offset)
2:
    cmp    %r11, %rdx
    jae    3f
    vxorpd %ymm2, %ymm2, %ymm2  # accumulator = 0
    mov    24(%rbp), %r8
    add    %rdx, %r8            # r8 = B + rj  (column block of row 0)
    xor    %r9d, %r9d           # k = 0
4:
    vbroadcastsd (%rdi,%r9,8), %ymm0   # A[i][k]
    vmovupd (%r8), %ymm1        # B[k][j .. j+3]
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    add    %rsi, %r8            # next B row, same columns
    inc    %r9
    cmp    %r13, %r9            # k < nk ?
    jb     4b
    vmovupd %ymm2, (%rcx,%rdx)  # store E[i][j .. j+3]
    add    $32, %rdx
    jmp    2b
3:
    mov    %r12, %r11
    shl    $3, %r11             # r11 = nj*8 (total byte width)
5:
    cmp    %r11, %rdx
    jae    6f
    vxorpd %xmm2, %xmm2, %xmm2  # scalar accumulator = 0
    mov    24(%rbp), %r8
    add    %rdx, %r8            # r8 = B + rj
    xor    %r9d, %r9d
7:
    vmovsd (%rdi,%r9,8), %xmm0  # A[i][k]
    vmulsd (%r8), %xmm0, %xmm1  # * B[k][j]
    vaddsd %xmm1, %xmm2, %xmm2
    add    %rsi, %r8
    inc    %r9
    cmp    %r13, %r9
    jb     7b
    vmovsd %xmm2, (%rcx,%rdx)   # store E[i][j]
    add    $8, %rdx
    jmp    5b
6:
    add    %r10, %rdi           # pa += strideA
    add    %rsi, %rcx           # pe += strideE
    inc    %rax
    cmp    %rbx, %rax           # i < ni ?
    jb     1b

# ------------------------- Phase 2: F = C * D -------------------------
# C: nj x nm (stride nm*8), D: nm x nl (stride nl*8), F: nj x nl (stride nl*8)
    mov    %r15, %r10
    shl    $3, %r10             # r10 = strideC = nm*8
    mov    %r14, %rsi
    shl    $3, %rsi             # rsi = strideD = strideF = nl*8
    mov    40(%rbp), %rdi       # rdi = C (row base)
    mov    32(%rbp), %rcx       # rcx = F (row base)
    xor    %eax, %eax           # i = 0
1:
    mov    %r14, %r11
    and    $-4, %r11
    shl    $3, %r11
    xor    %edx, %edx
2:
    cmp    %r11, %rdx
    jae    3f
    vxorpd %ymm2, %ymm2, %ymm2
    mov    48(%rbp), %r8
    add    %rdx, %r8            # r8 = D + rj
    xor    %r9d, %r9d
4:
    vbroadcastsd (%rdi,%r9,8), %ymm0   # C[i][k]
    vmovupd (%r8), %ymm1        # D[k][j .. j+3]
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    add    %rsi, %r8
    inc    %r9
    cmp    %r15, %r9            # k < nm ?
    jb     4b
    vmovupd %ymm2, (%rcx,%rdx)
    add    $32, %rdx
    jmp    2b
3:
    mov    %r14, %r11
    shl    $3, %r11
5:
    cmp    %r11, %rdx
    jae    6f
    vxorpd %xmm2, %xmm2, %xmm2
    mov    48(%rbp), %r8
    add    %rdx, %r8
    xor    %r9d, %r9d
7:
    vmovsd (%rdi,%r9,8), %xmm0  # C[i][k]
    vmulsd (%r8), %xmm0, %xmm1  # * D[k][j]
    vaddsd %xmm1, %xmm2, %xmm2
    add    %rsi, %r8
    inc    %r9
    cmp    %r15, %r9
    jb     7b
    vmovsd %xmm2, (%rcx,%rdx)
    add    $8, %rdx
    jmp    5b
6:
    add    %r10, %rdi           # pc += strideC
    add    %rsi, %rcx           # pf += strideF
    inc    %rax
    cmp    %r12, %rax           # i < nj ?
    jb     1b

# ------------------------- Phase 3: G = E * F -------------------------
# E: ni x nj (stride nj*8), F: nj x nl (stride nl*8), G: ni x nl (stride nl*8)
    mov    %r12, %r10
    shl    $3, %r10             # r10 = strideE = nj*8
    mov    %r14, %rsi
    shl    $3, %rsi             # rsi = strideF = strideG = nl*8
    mov    (%rsp), %rdi         # rdi = E (row base; re-read the saved pointer)
    mov    56(%rbp), %rcx       # rcx = G (row base)
    xor    %eax, %eax           # i = 0
1:
    mov    %r14, %r11
    and    $-4, %r11
    shl    $3, %r11
    xor    %edx, %edx
2:
    cmp    %r11, %rdx
    jae    3f
    vxorpd %ymm2, %ymm2, %ymm2
    mov    32(%rbp), %r8
    add    %rdx, %r8            # r8 = F + rj
    xor    %r9d, %r9d
4:
    vbroadcastsd (%rdi,%r9,8), %ymm0   # E[i][k]
    vmovupd (%r8), %ymm1        # F[k][j .. j+3]
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    add    %rsi, %r8
    inc    %r9
    cmp    %r12, %r9            # k < nj ?
    jb     4b
    vmovupd %ymm2, (%rcx,%rdx)
    add    $32, %rdx
    jmp    2b
3:
    mov    %r14, %r11
    shl    $3, %r11
5:
    cmp    %r11, %rdx
    jae    6f
    vxorpd %xmm2, %xmm2, %xmm2
    mov    32(%rbp), %r8
    add    %rdx, %r8
    xor    %r9d, %r9d
7:
    vmovsd (%rdi,%r9,8), %xmm0  # E[i][k]
    vmulsd (%r8), %xmm0, %xmm1  # * F[k][j]
    vaddsd %xmm1, %xmm2, %xmm2
    add    %rsi, %r8
    inc    %r9
    cmp    %r12, %r9
    jb     7b
    vmovsd %xmm2, (%rcx,%rdx)
    add    $8, %rdx
    jmp    5b
6:
    add    %r10, %rdi           # pe += strideE
    add    %rsi, %rcx           # pg += strideG
    inc    %rax
    cmp    %rbx, %rax           # i < ni ?
    jb     1b

    vzeroupper
    add    $8, %rsp             # discard the saved E pointer slot
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size mm3, .-mm3
