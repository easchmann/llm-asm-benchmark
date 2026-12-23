# trmm(m, n, alpha, A, B)
#   A : m x m, row-major, unit lower triangular (only A[k][i], k > i, are read)
#   B : m x n, row-major, updated in place to
#         B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
# System V ABI: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
# Uses AVX (256-bit), AVX-512 is not used.

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12

        # ymm0 = alpha broadcast to all 4 lanes (AVX only: dup + insert).
        vmovddup        %xmm0, %xmm0
        vinsertf128     $1, %xmm0, %ymm0, %ymm0

        movq    %rsi, %r12
        andq    $-4, %r12               # r12 = n & ~3  (vector chord length)

        movq    %rcx, %r8               # r8 = row pointer of B[i], i = 0
        leaq    (%rdx, %rdi, 8), %rax   # rax = &A[k][i] for the first k = i+1
        xorl    %r9d, %r9d              # i = 0

# ---------------------------------------------------------------- i loop
.L_i:
        cmpq    %rdi, %r9
        jge     .L_exit

        movq    %rdi, %r11              # k iterations = m - i - 1
        subq    %r9, %r11
        subq    $1, %r11

        leaq    (%r8, %rsi, 8), %r10    # r10 = row pointer of B[i+1]

# ---------------------------------------------------------------- k loop
.L_k:
        testq   %r11, %r11
        jle     .L_kend

        vbroadcastsd (%rax), %ymm2      # a = A[k][i] (all lanes)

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
        leaq    (%rax, %rdi, 8), %rax   # A[k+1][i] = A[k][i] + 8*m
        leaq    (%r10, %rsi, 8), %r10   # next row of B
        decq    %r11
        jmp     .L_k

# ------------------------------------------------- scale row i by alpha
.L_kend:
        xorl    %ebx, %ebx
        testq   %r12, %r12
        jle     .L_sct_init
.L_scv:
        vmovupd (%r8, %rbx, 8), %ymm4
        vmulpd  %ymm0, %ymm4, %ymm4
        vmovupd %ymm4, (%r8, %rbx, 8)
        addq    $4, %rbx
        cmpq    %r12, %rbx
        jl      .L_scv

.L_sct_init:
        cmpq    %rsi, %r12
        jge     .L_inext
        movq    %r12, %rbx
.L_sct:
        vmovsd  (%r8, %rbx, 8), %xmm4
        vmulsd  %xmm0, %xmm4, %xmm4
        vmovsd  %xmm4, (%r8, %rbx, 8)
        incq    %rbx
        cmpq    %rsi, %rbx
        jl      .L_sct

# ------------------------------------------------------ advance row i
.L_inext:
        incq    %r9
        leaq    (%r8, %rsi, 8), %r8     # B row i+1
        leaq    (%rax, %rdi, 8), %rax   # + 8*m ...
        addq    $8, %rax                # ... + 8  =>  8*(m+1)
        jmp     .L_i

# -------------------------------------------------------------- return
.L_exit:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
