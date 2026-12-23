# trmm(m, n, alpha, A, B)
#   A : m x m, row-major, unit lower triangular; only A[k][i] for k > i is read
#   B : m x n, row-major, updated in place:
#         B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
#
# System V ABI: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
# Uses AVX (256-bit) + SSE2 scalar; no AVX-512, no calls.
#
# Register usage:
#   rdi = m                      rsi = n
#   r8  = &B[i][0]               r10 = &B[k][0]
#   rdx = &A[i+1][i]  (row spine, +8*(m+1) per i)
#   rax = &A[k][i]   (k cursor, +8*m per k)
#   r9  = i                      r11 = remaining k iterations
#   r12 = n & ~3                 rbx = j
#   ymm0 = alpha broadcast       ymm2 = A[k][i] broadcast

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12

        # ymm0 = alpha duplicated into all four lanes
        vmovddup        %xmm0, %xmm0
        vinsertf128     $1, %xmm0, %ymm0, %ymm0

        movq    %rsi, %r12
        andq    $-4, %r12               # r12 = n & ~3  (vector chord length)

        movq    %rcx, %r8               # r8 = &B[0][0]
        leaq    (%rdx, %rdi, 8), %rdx   # rdx = &A[i+1][i] with i = 0 -> A[1][0]
        xorl    %r9d, %r9d              # i = 0

# ------------------------------------------------------------------ i loop
.L_i:
        cmpq    %rdi, %r9
        jge     .L_exit

        # number of k iterations = m - i - 1
        movq    %rdi, %r11
        subq    %r9, %r11
        subq    $1, %r11

        movq    %rdx, %rax              # rax = &A[k][i], first k = i+1
        leaq    (%r8, %rsi, 8), %r10    # r10 = &B[k][0], first k = i+1

# ------------------------------------------------------------------ k loop
.L_k:
        testq   %r11, %r11
        jle     .L_kend

        vbroadcastsd    (%rax), %ymm2   # ymm2 = A[k][i] in every lane

        xorl    %ebx, %ebx              # j = 0
        testq   %r12, %r12
        jle     .L_ktail
.L_kvec:
        vmovupd (%r8, %rbx, 8), %ymm4   # B[i][j..j+3]
        vmovupd (%r10, %rbx, 8), %ymm3  # B[k][j..j+3]
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r8, %rbx, 8)
        addq    $4, %rbx
        cmpq    %r12, %rbx
        jl      .L_kvec

.L_ktail:                               # scalar tail j = n&~3 .. n-1
        cmpq    %rsi, %r12
        jge     .L_knext
        movq    %r12, %rbx
.L_kt:
        vmovsd  (%r8, %rbx, 8), %xmm4
        vmovsd  (%r10, %rbx, 8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%r8, %rbx, 8)
        incq    %rbx
        cmpq    %rsi, %rbx
        jl      .L_kt

.L_knext:
        leaq    (%rax, %rdi, 8), %rax   # next A row, same column (+8*m)
        leaq    (%r10, %rsi, 8), %r10   # next B row (+8*n)
        decq    %r11
        jmp     .L_k

# ----------------------------------------------- scale row i by alpha
.L_kend:
        xorl    %ebx, %ebx
        testq   %r12, %r12
        jle     .L_stail
.L_svec:
        vmovupd (%r8, %rbx, 8), %ymm4
        vmulpd  %ymm0, %ymm4, %ymm4
        vmovupd %ymm4, (%r8, %rbx, 8)
        addq    $4, %rbx
        cmpq    %r12, %rbx
        jl      .L_svec

.L_stail:
        cmpq    %rsi, %r12
        jge     .L_inext
        movq    %r12, %rbx
.L_st:
        vmovsd  (%r8, %rbx, 8), %xmm4
        vmulsd  %xmm0, %xmm4, %xmm4
        vmovsd  %xmm4, (%r8, %rbx, 8)
        incq    %rbx
        cmpq    %rsi, %rbx
        jl      .L_st

# ------------------------------------------------- advance to row i+1
.L_inext:
        incq    %r9
        leaq    (%r8, %rsi, 8), %r8           # r8 = &B[i+1][0]
        leaq    8(%rdx, %rdi, 8), %rdx        # rdx = &A[i+2][i+1]  (+8*(m+1))
        jmp     .L_i

# ------------------------------------------------------------- return
.L_exit:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
