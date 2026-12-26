/* long lu(long n, double *A, long *ipiv)
 * rdi = n, rsi = A, rdx = ipiv  ->  rax = info
 *
 * LU factorization with partial pivoting (dgetrf-style).
 * On return A holds L (unit lower, below diagonal) and U (upper).
 * ipiv[k] = row interchanged with row k at step k.
 * Returns k+1 for the first step k with a zero pivot, else 0.
 *
 * Callee-saved register use:
 *   rbx = n, r12 = A, r13 = ipiv, r14 = k, r15 = info
 *   r8  = 8*n (row stride in bytes)
 *   xmm3 = 0x7fffffffffffffff mask in every lane (for |x|)
 */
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

    movq    %rdi, %rbx              # n
    movq    %rsi, %r12              # A
    movq    %rdx, %r13              # ipiv
    xorl    %r15d, %r15d            # info = 0
    xorl    %r14d, %r14d            # k = 0
    leaq    (,%rbx,8), %r8          # row stride = 8*n bytes

    vpcmpeqd %xmm3, %xmm3, %xmm3    # abs mask: all ones ...
    vpsrlq  $1, %xmm3, %xmm3        # ... shifted right by 1

    /* ---------------- main loop over step k ---------------- */
.Lkloop:
    cmpq    %rbx, %r14
    jge     .Ldone

    /* ---- pivot search: max |A[i*n+k]| over i = k..n-1 ---- */
    movq    %r14, %rax
    imulq   %rbx, %rax
    addq    %r14, %rax              # k*n + k
    leaq    (%r12,%rax,8), %rcx     # p = &A[k*n+k]

    vmovsd  (%rcx), %xmm0
    vandpd  %xmm3, %xmm0, %xmm0     # max = |A[k*n+k]|
    movq    %r14, %rax              # piv = k
    leaq    1(%r14), %r10           # i = k+1
.Lpivloop:
    cmpq    %rbx, %r10
    jge     .Lpivdone
    addq    %r8, %rcx               # advance one row, same column
    vmovsd  (%rcx), %xmm1
    vandpd  %xmm3, %xmm1, %xmm1     # |A[i*n+k]|
    vcomisd %xmm0, %xmm1            # candidate > max ?
    jbe     .Lpivnext               # strict >: keeps smallest index on ties
    vmovapd %xmm1, %xmm0            # max = candidate
    movq    %r10, %rax              # piv = i
.Lpivnext:
    incq    %r10
    jmp     .Lpivloop
.Lpivdone:
    movq    %rax, (%r13,%r14,8)     # ipiv[k] = piv

    /* pivot is zero iff the max magnitude is zero */
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm0
    jp      .Lnonzero               # NaN: treat as usable pivot
    je      .Lzeropiv
.Lnonzero:
    /* ---- interchange rows k and piv (all n columns) ---- */
    cmpq    %r14, %rax
    je      .Lnoswap
    movq    %r14, %rcx
    imulq   %rbx, %rcx
    leaq    (%r12,%rcx,8), %rsi     # row k
    movq    %rax, %rcx
    imulq   %rbx, %rcx
    leaq    (%r12,%rcx,8), %rdi     # row piv
    leaq    -4(%rbx), %rdx          # n-4
    xorl    %ecx, %ecx              # j = 0
.Lswapvec:
    cmpq    %rdx, %rcx              # vector part: while j <= n-4
    jg      .Lswaptail
    vmovupd (%rsi,%rcx,8), %ymm0
    vmovupd (%rdi,%rcx,8), %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .Lswapvec
.Lswaptail:
    cmpq    %rbx, %rcx
    jge     .Lnoswap
    vmovsd  (%rsi,%rcx,8), %xmm0
    vmovsd  (%rdi,%rcx,8), %xmm1
    vmovsd  %xmm1, (%rsi,%rcx,8)
    vmovsd  %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .Lswaptail
.Lnoswap:
    /* rsi = &A[k*n]; xmm4 = pivot value A[k*n+k] */
    movq    %r14, %rcx
    imulq   %rbx, %rcx
    leaq    (%r12,%rcx,8), %rsi
    vmovsd  (%rsi,%r14,8), %xmm4

    /* ---- scale column k below the diagonal ---- */
    leaq    (%rsi,%r8), %rdi        # &A[(k+1)*n]
    leaq    1(%r14), %r9            # i = k+1
.Lscaleloop:
    cmpq    %rbx, %r9
    jge     .Lscaledone
    vmovsd  (%rdi,%r14,8), %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0     # A[i*n+k] /= pivot
    vmovsd  %xmm0, (%rdi,%r14,8)
    addq    %r8, %rdi
    incq    %r9
    jmp     .Lscaleloop
.Lscaledone:
    /* ---- rank-1 update of trailing submatrix ----
       row_i[j] -= L_ik * row_k[j], i,j = k+1..n-1 */
    leaq    -3(%rbx), %r11          # vector loop runs while j < n-3
    leaq    (%rsi,%r8), %rdi        # row i, i = k+1
    leaq    1(%r14), %r9
.Lupdrow:
    cmpq    %rbx, %r9
    jge     .Lupddone
    vbroadcastsd (%rdi,%r14,8), %ymm6   # L_ik in all 4 lanes
    leaq    1(%r14), %rcx           # j = k+1
.Lupdvec:
    cmpq    %r11, %rcx              # while j+4 <= n
    jge     .Lupdtail
    vmovupd (%rsi,%rcx,8), %ymm1    # row k block
    vmulpd  %ymm6, %ymm1, %ymm1     # L_ik * row_k
    vmovupd (%rdi,%rcx,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .Lupdvec
.Lupdtail:
    cmpq    %rbx, %rcx
    jge     .Lupdnext
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdi,%r14,8), %xmm1, %xmm1
    vmovsd  (%rdi,%rcx,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .Lupdtail
.Lupdnext:
    addq    %r8, %rdi
    incq    %r9
    jmp     .Lupdrow
.Lupddone:
    incq    %r14
    jmp     .Lkloop

    /* ---- zero pivot: no interchange, no divide, record first ---- */
.Lzeropiv:
    testq   %r15, %r15
    jne     .Lzskip
    leaq    1(%r14), %r15           # info = k+1 (first occurrence only)
.Lzskip:
    incq    %r14
    jmp     .Lkloop

.Ldone:
    movq    %r15, %rax              # return info
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   lu, .-lu

    .section .note.GNU-stack,"",@progbits
