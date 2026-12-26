# ----------------------------------------------------------------------
# long lu(long n, double *A, long *ipiv)
#
# LU factorization with partial pivoting (unblocked, LAPACK dgetrf style).
#   A   : n x n, row-major, overwritten with L (below diag) and U.
#   ipiv: ipiv[k] = row index of pivot for step k.
#   Returns k+1 for the first step k with a zero pivot, else 0.
#
# System V ABI: rdi = n, rsi = A, rdx = ipiv.
# Only SSE2/AVX(1) instructions are used. No external calls.
# ----------------------------------------------------------------------

    .text
    .globl  lu
    .type   lu, @function

lu:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # r12 = n
    movq    %rsi, %r13              # r13 = A
    movq    %rdx, %r14              # r14 = ipiv
    xorl    %ebp, %ebp              # rbp = info = 0
    xorl    %r15d, %r15d            # r15 = k = 0
    leaq    (,%r12,8), %r8          # r8  = 8*n = row stride (bytes)

    vmovdqu .Labsmask(%rip), %xmm15 # xmm15 = fabs() mask

# ================= outer elimination loop over k =================
.k_loop:
    cmpq    %r12, %r15
    jge     .done

# ---- pivot search: piv = argmax_{i>=k} |A[i*n+k]| (smallest index) ----
    movq    %r15, %rax
    imulq   %r12, %rax
    addq    %r15, %rax
    leaq    (%r13,%rax,8), %rcx     # rcx = &A[k*n+k]

    vmovsd  (%rcx), %xmm1
    vandpd  %xmm15, %xmm1, %xmm1    # max  = |A[k][k]|
    movq    %r15, %rbx              # piv  = k
    movq    %r15, %rdx              # i    = k

.piv_loop:
    vmovsd  (%rcx), %xmm0
    vandpd  %xmm15, %xmm0, %xmm0    # v = |A[i][k]|
    vucomisd %xmm1, %xmm0           # v ? max
    jbe     .piv_next               # v <= max (or NaN): keep old pivot
    vmovapd %xmm0, %xmm1            # max = v
    movq    %rdx, %rbx              # piv = i
.piv_next:
    addq    %r8, %rcx               # next row in column k
    incq    %rdx
    cmpq    %r12, %rdx
    jb      .piv_loop

    movq    %rbx, (%r14,%r15,8)     # ipiv[k] = piv

# ---- zero pivot?  (max |.| == 0  <=>  pivot element == 0) ----
    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm1
    jp      .nonzero                # NaN: behaves as "not zero"
    jz      .zero_pivot

.nonzero:
    movq    %r15, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r10     # r10 = &A[k][0]
    leaq    (%r10,%r15,8), %r9      # r9  = &A[k][k]

# ---- swap rows k and piv (entire rows, 0..n-1) ----
    cmpq    %rbx, %r15
    je      .after_swap
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rsi     # rsi = &A[piv][0]
    movq    %r10, %rcx              # rcx = &A[k][0]
    xorl    %edi, %edi              # j = 0
.swap_loop:
    movq    %r12, %rax
    subq    %rdi, %rax              # remaining = n - j
    cmpq    $4, %rax
    jl      .swap_t2
    vmovupd (%rcx,%rdi,8), %ymm0
    vmovupd (%rsi,%rdi,8), %ymm1
    vmovupd %ymm1, (%rcx,%rdi,8)
    vmovupd %ymm0, (%rsi,%rdi,8)
    addq    $4, %rdi
    jmp     .swap_loop
.swap_t2:
    cmpq    $2, %rax
    jl      .swap_t1
    vmovupd (%rcx,%rdi,8), %xmm0
    vmovupd (%rsi,%rdi,8), %xmm1
    vmovupd %xmm1, (%rcx,%rdi,8)
    vmovupd %xmm0, (%rsi,%rdi,8)
    addq    $2, %rdi
    subq    $2, %rax
.swap_t1:
    testq   %rax, %rax
    jle     .after_swap
    vmovsd  (%rcx,%rdi,8), %xmm0
    vmovsd  (%rsi,%rdi,8), %xmm1
    vmovsd  %xmm1, (%rcx,%rdi,8)
    vmovsd  %xmm0, (%rsi,%rdi,8)
.after_swap:

    vmovsd  (%r9), %xmm3            # xmm3 = pivot = A[k][k]

# ---- for i = k+1..n-1: A[i][k] /= pivot; then rank-1 update ----
    leaq    1(%r15), %rbx           # i = k+1
    movq    %r9, %rcx
    addq    %r8, %rcx               # rcx = &A[k+1][k]
.i_loop:
    cmpq    %r12, %rbx
    jge     .k_next

    vmovsd  (%rcx), %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0     # lik = A[i][k] / pivot
    vmovsd  %xmm0, (%rcx)
    vbroadcastsd (%rcx), %ymm4      # ymm4 = {lik,lik,lik,lik}

    leaq    8(%r9), %rdx            # rdx = &A[k][k+1]
    leaq    8(%rcx), %rsi           # rsi = &A[i][k+1]
    movq    %r12, %rax
    subq    %r15, %rax
    decq    %rax                    # rax = count = n-k-1
    xorl    %edi, %edi              # j offset = 0
.j_loop:
    movq    %rax, %r11
    subq    %rdi, %r11              # remaining
    cmpq    $4, %r11
    jl      .j_t2
    vmovupd (%rdx,%rdi,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm6     # lik * A[k][j..j+3]
    vmovupd (%rsi,%rdi,8), %ymm7
    vsubpd  %ymm6, %ymm7, %ymm7     # A[i][j..] -= lik*A[k][j..]
    vmovupd %ymm7, (%rsi,%rdi,8)
    addq    $4, %rdi
    jmp     .j_loop
.j_t2:
    cmpq    $2, %r11
    jl      .j_t1
    vmovupd (%rdx,%rdi,8), %xmm5
    vmulpd  %xmm4, %xmm5, %xmm6
    vmovupd (%rsi,%rdi,8), %xmm7
    vsubpd  %xmm6, %xmm7, %xmm7
    vmovupd %xmm7, (%rsi,%rdi,8)
    addq    $2, %rdi
    subq    $2, %r11
.j_t1:
    testq   %r11, %r11
    jle     .j_done
    vmovsd  (%rdx,%rdi,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm6
    vmovsd  (%rsi,%rdi,8), %xmm7
    vsubsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%rsi,%rdi,8)
.j_done:
    addq    %r8, %rcx               # next row, same column k
    incq    %rbx
    jmp     .i_loop

# ---- zero pivot: record first occurrence, swap/divide nothing ----
.zero_pivot:
    testq   %rbp, %rbp
    jnz     .k_next
    leaq    1(%r15), %rbp           # info = k+1

.k_next:
    incq    %r15
    jmp     .k_loop

.done:
    movq    %rbp, %rax              # return info
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   lu, .-lu

    .section        .rodata
    .p2align        4
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .section        .note.GNU-stack,"",@progbits
