    .text
    .globl  lu
    .type   lu, @function

# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A (row-major n x n), rdx = ipiv
#   returns info in rax

lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    xorl    %ebx, %ebx              # info = 0
    xorl    %r12d, %r12d            # k = 0
    leaq    (,%rdi,8), %r14         # row stride in bytes = 8*n
    movq    %rsi, %r15              # &A[k][0], advanced by r14 each iteration

    movabsq $0x7fffffffffffffff, %rax
    vmovq   %rax, %xmm15            # fabs mask

.Lk_loop:
    # ---------- find pivot p = argmax_{i>=k} |A[i][k]| (first max) ----------
    movq    %r12, %r13              # p = k
    leaq    (%r15,%r12,8), %rcx     # &A[k][k]
    vmovsd  (%rcx), %xmm0
    vandpd  %xmm15, %xmm0, %xmm0    # best = |A[k][k]|
    leaq    1(%r12), %rax           # i = k+1
    cmpq    %rdi, %rax
    jge     .Lscan_done
.Lscan_loop:
    addq    %r14, %rcx              # &A[i][k]
    vmovsd  (%rcx), %xmm1
    vandpd  %xmm15, %xmm1, %xmm1    # |A[i][k]|
    vucomisd %xmm0, %xmm1           # compare value vs best
    jbe     .Lscan_next             # <= (or unordered): keep old p
    vmovapd %xmm1, %xmm0
    movq    %rax, %r13              # p = i
.Lscan_next:
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lscan_loop
.Lscan_done:
    movq    %r13, (%rdx,%r12,8)     # ipiv[k] = p

    # ---------- test A[p][k] against zero ----------
    movq    %r13, %rax
    imulq   %r14, %rax
    addq    %rsi, %rax              # &A[p][0]
    vmovsd  (%rax,%r12,8), %xmm1    # pivot value A[p][k]
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm1
    jp      .Lpivot_nz              # unordered => != 0
    je      .Lpivot_z               # equal => zero pivot

.Lpivot_nz:
    # ---------- swap rows k and p (all n columns), if different ----------
    cmpq    %r12, %r13
    je      .Lscale
    movq    %r15, %rcx              # row k base
    movq    %rax, %r8               # row p base
    xorl    %r9d, %r9d              # j = 0
.Lswap_vec:
    leaq    4(%r9), %r10
    cmpq    %rdi, %r10
    jg      .Lswap_tail
    vmovupd (%rcx,%r9,8), %ymm3
    vmovupd (%r8,%r9,8), %ymm4
    vmovupd %ymm4, (%rcx,%r9,8)
    vmovupd %ymm3, (%r8,%r9,8)
    addq    $4, %r9
    jmp     .Lswap_vec
.Lswap_tail:
    cmpq    %rdi, %r9
    jge     .Lscale
    vmovsd  (%rcx,%r9,8), %xmm3
    vmovsd  (%r8,%r9,8), %xmm4
    vmovsd  %xmm4, (%rcx,%r9,8)
    vmovsd  %xmm3, (%r8,%r9,8)
    incq    %r9
    jmp     .Lswap_tail

.Lscale:
    # ---------- A[i][k] /= A[k][k] for i = k+1..n-1 ----------
    # xmm1 still holds the pivot value (= A[k][k] after the swap)
    leaq    (%r15,%r12,8), %rcx     # &A[k][k]
    leaq    1(%r12), %rax           # i = k+1
    cmpq    %rdi, %rax
    jge     .Lupdate
.Ldiv_loop:
    addq    %r14, %rcx              # &A[i][k]
    vmovsd  (%rcx), %xmm3
    vdivsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ldiv_loop
    jmp     .Lupdate

.Lpivot_z:
    # ---------- singular pivot: record first occurrence ----------
    testq   %rbx, %rbx
    jnz     .Lupdate
    leaq    1(%r12), %rbx           # info = k+1

.Lupdate:
    # ---------- A[i][j] -= A[i][k] * A[k][j], i,j = k+1..n-1 ----------
    leaq    1(%r12), %r13           # i = k+1
    cmpq    %rdi, %r13
    jge     .Lk_next
    leaq    8(%r15,%r12,8), %r9     # &A[k][k+1]
    movq    %r15, %rcx              # row i base (pre-advanced below)
.Lupd_i:
    addq    %r14, %rcx              # &A[i][0]
    vbroadcastsd (%rcx,%r12,8), %ymm5   # f = A[i][k], all 4 lanes
    leaq    8(%rcx,%r12,8), %r10    # &A[i][k+1]
    movq    %r9, %r11               # &A[k][k+1]
    leaq    1(%r12), %r8            # j = k+1
.Lupd_jvec:
    leaq    4(%r8), %rax
    cmpq    %rdi, %rax
    jg      .Lupd_jtail
    vmovupd (%r11), %ymm3           # A[k][j..j+3]
    vmulpd  %ymm5, %ymm3, %ymm3     # f * A[k][j..j+3]
    vmovupd (%r10), %ymm4           # A[i][j..j+3]
    vsubpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r10)
    addq    $32, %r11
    addq    $32, %r10
    addq    $4, %r8
    jmp     .Lupd_jvec
.Lupd_jtail:
    cmpq    %rdi, %r8
    jge     .Lupd_inext
    vmovsd  (%r11), %xmm3
    vmulsd  %xmm5, %xmm3, %xmm3
    vmovsd  (%r10), %xmm4
    vsubsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r10)
    addq    $8, %r11
    addq    $8, %r10
    incq    %r8
    jmp     .Lupd_jtail
.Lupd_inext:
    incq    %r13
    cmpq    %rdi, %r13
    jl      .Lupd_i

.Lk_next:
    addq    %r14, %r15              # next row-k base
    incq    %r12
    cmpq    %rdi, %r12
    jl      .Lk_loop

    movq    %rbx, %rax              # return info
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   lu, .-lu

    .section .note.GNU-stack,"",@progbits
