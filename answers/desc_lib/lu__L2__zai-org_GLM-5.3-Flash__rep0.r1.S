# long lu(long n, double *A, long *ipiv)
# rdi = n, rsi = A (n x n, row-major), rdx = ipiv (n longs)
# Computes P A = L U in place; returns k+1 for the first zero-pivot step, else 0.
#
# Register use:
#   r12 = k          r13 = n          r14 = A          r15 = ipiv
#   rbx = first zero-pivot step (0 = none)            r10 = 8*n (row stride)
#   rbp = pivot-row segment base, r9 = k*n (later segment length)

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .p2align 4
    .globl lu
    .type  lu, @function
lu:
    push  %rbx
    push  %rbp
    push  %r12
    push  %r13
    push  %r14
    push  %r15

    mov   %rdi, %r13              # n
    mov   %rsi, %r14              # A
    mov   %rdx, %r15              # ipiv
    mov   %r13, %r10
    shl   $3, %r10                # r10 = 8*n  (bytes per row)
    xor   %ebx, %ebx              # no zero pivot seen yet
    xor   %r12d, %r12d            # k = 0

.Louter:
    mov   %r12, %rax
    imul  %r13, %rax              # rax = k*n
    mov   %rax, %r9               # r9 = k*n

    # ---------- pivot search in column k, rows k .. n-1 ----------
    lea   (%r14, %r9, 8), %rcx
    lea   (%rcx, %r12, 8), %rcx   # rcx = &A[k*n + k]
    vmovsd (%rcx), %xmm0
    vandpd .Labsmask(%rip), %xmm0, %xmm0
    vmovapd %xmm0, %xmm6          # best absolute value
    mov   %r12, %r8               # best row index (= k)
    lea   1(%r12), %rsi           # i = k+1
    cmp   %r13, %rsi
    jae   .Lfind_done
.Lfind:
    add   %r10, %rcx              # rcx = &A[i*n + k]
    vmovsd (%rcx), %xmm0
    vandpd .Labsmask(%rip), %xmm0, %xmm0
    vucomisd %xmm6, %xmm0         # |x| > best ?  (unordered/<= keeps earliest)
    jbe   .Lfind_next
    vmovapd %xmm0, %xmm6
    mov   %rsi, %r8
.Lfind_next:
    inc   %rsi
    cmp   %r13, %rsi
    jb    .Lfind
.Lfind_done:
    mov   %r8, (%r15, %r12, 8)    # ipiv[k] = pivot row index

    # ---------- swap rows k and pivot row (full rows) ----------
    lea   (%r14, %r9, 8), %rcx    # row k base
    cmp   %r12, %r8
    je    .Lnoswap
    mov   %r8, %rax
    sub   %r12, %rax              # row delta = pivot_index - k
    imul  %r10, %rax              # byte delta = delta * 8*n
    lea   (%rcx, %rax, 1), %rdx   # pivot row base
    xor   %esi, %esi
.Lswap:
    vmovsd (%rcx, %rsi, 8), %xmm0
    vmovsd (%rdx, %rsi, 8), %xmm1
    vmovsd %xmm1, (%rcx, %rsi, 8)
    vmovsd %xmm0, (%rdx, %rsi, 8)
    inc   %rsi
    cmp   %r13, %rsi
    jb    .Lswap
.Lnoswap:

    # ---------- check pivot value A[k*n + k] (after swap) ----------
    lea   (%r14, %r9, 8), %rdi
    vmovsd (%rdi, %r12, 8), %xmm0 # pivot
    xorps %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    jne   .Lhave_pivot            # pivot != 0 -> eliminate
    # zero pivot: column is all zero below (and incl.) row k
    test  %rbx, %rbx
    jnz   .Lnextk
    lea   1(%r12), %rax
    mov   %rax, %rbx              # first zero step: k+1
    jmp   .Lnextk

.Lhave_pivot:
    # ---------- scale multipliers: A[i*n+k] /= pivot, i = k+1 .. n-1 ----------
    lea   (%r14, %r9, 8), %rcx
    lea   (%rcx, %r12, 8), %rcx   # &A[k*n + k]
    lea   1(%r12), %rsi           # i = k+1
.Lmult:
    cmp   %r13, %rsi
    jae   .Lmult_done
    add   %r10, %rcx              # &A[i*n + k]
    vmovsd (%rcx), %xmm1
    vdivsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rcx)
    inc   %rsi
    jmp   .Lmult
.Lmult_done:

    # ---------- rank-1 update of trailing submatrix ----------
    # rdi = row k base (kept), rcx = multiplier column ptr, rdx = row segment ptr
    lea   (%rdi, %r13, 8), %rcx
    lea   (%rcx, %r12, 8), %rcx   # &A[(k+1)*n + k]      (multiplier column)
    mov   %rcx, %rdx
    add   $8, %rdx                # &A[(k+1)*n + k + 1]  (row i segment start)
    lea   (%rdi, %r12, 8), %rbp
    add   $8, %rbp                # &A[k*n + k + 1]      (pivot row segment)
    mov   %r13, %r9
    sub   %r12, %r9
    dec   %r9                     # r9 = m = n - k - 1
    lea   1(%r12), %rsi           # i = k+1
.Li_loop:
    cmp   %r13, %rsi
    jae   .Lu_done
    mov   %r9, %r11               # remaining elements in row segment
    vbroadcastsd (%rcx), %ymm0    # ymm0 = l (multiplier of this row)
    mov   %rbp, %r8               # pivot row segment pointer
.Lv4:
    cmp   $4, %r11
    jb    .Lv2
    vmovupd (%rdx), %ymm1
    vmulpd (%r8), %ymm0, %ymm2    # l * pivot-row
    vsubpd %ymm2, %ymm1, %ymm1    # A - l * pivot-row
    vmovupd %ymm1, (%rdx)
    add   $32, %r8
    add   $32, %rdx
    sub   $4, %r11
    jmp   .Lv4
.Lv2:
    cmp   $2, %r11
    jb    .Lv1
    vmovupd (%rdx), %xmm1
    vmulpd (%r8), %xmm0, %xmm2
    vsubpd %xmm2, %xmm1, %xmm1
    vmovupd %xmm1, (%rdx)
    add   $16, %r8
    add   $16, %rdx
    sub   $2, %r11
.Lv1:
    test  %r11, %r11
    je    .Lvdone
    vmovsd (%rdx), %xmm1
    vmulsd (%r8), %xmm0, %xmm2
    vsubsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
.Lvdone:
    add   %r10, %rcx              # next row's multiplier
    add   %r10, %rdx              # next row's data segment
    inc   %rsi
    jmp   .Li_loop
.Lu_done:
.Lnextk:
    inc   %r12
    cmp   %r13, %r12
    jb    .Louter

    mov   %rbx, %rax              # first zero-pivot index + 1, or 0
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbp
    pop   %rbx
    ret
    .size lu, .-lu
