/* call-id: 451382 */
/*
 * long lu(long n, double *A, long *ipiv)
 *
 * LU factorisation with partial pivoting, in place.
 * A: n x n row-major double matrix, overwritten with L (strictly below the
 *    diagonal) and U (on and above the diagonal).
 * ipiv: n entries; ipiv[k] = pivot row index chosen for column k.
 * Returns k+1 of the first column whose largest (by |.|) entry was zero,
 * or 0 if no such column exists.
 *
 * GNU assembler, AT&T syntax, System V AMD64. Uses SSE2/AVX/AVX2 only.
 */

    .text
    .globl  lu
    .type   lu, @function
    .p2align 4
lu:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx                # rbx = n
    mov     %rsi, %r12                # r12 = A
    mov     %rdx, %r13                # r13 = ipiv
    mov     %rdi, %rbp
    shl     $3, %rbp                  # rbp = 8*n  (row stride in bytes)
    mov     $-1, %r15                 # r15 = first zero-pivot column (-1 = none)
    xor     %r14d, %r14d              # r14 = k = 0
    vbroadcastsd .Labs(%rip), %ymm4   # ymm4 = abs mask (clear sign bits)

    .p2align 4
.Lk_loop:
    cmp     %rbx, %r14
    jge     .Ldone

    /* ---------- pivot search in column k, rows k..n-1 ---------- */
    mov     %r14, %rax
    imul    %rbp, %rax                # rax = k * 8n (row offset)
    lea     (%r12,%rax), %rcx         # row k base
    lea     (%rcx,%r14,8), %rcx       # &A[k][k]
    mov     %r14, %r8                 # p = k
    vmovsd  (%rcx), %xmm0
    vandpd  %xmm4, %xmm0, %xmm0       # |A[k][k]|
    mov     %rcx, %r9                 # walk the column downwards
    mov     %r14, %rax                # i = k
.Lps:
    inc     %rax
    cmp     %rbx, %rax
    jge     .Lps_done
    add     %rbp, %r9
    vmovsd  (%r9), %xmm1
    vandpd  %xmm4, %xmm1, %xmm1       # |A[i][k]|
    vcomisd %xmm0, %xmm1              # strictly greater -> new max (first wins ties)
    jbe     .Lps
    vmovapd %xmm1, %xmm0
    mov     %rax, %r8
    jmp     .Lps
.Lps_done:
    mov     %r8, (%r13,%r14,8)        # ipiv[k] = p

    /* ---------- swap rows k and p over their full length ---------- */
    cmp     %r14, %r8
    je      .Lno_swap
    mov     %r14, %rax
    imul    %rbp, %rax                # byte offset of row k
    lea     (%r12,%rax), %r10         # row k
    mov     %r8, %rax
    imul    %rbp, %rax                # byte offset of row p
    lea     (%r12,%rax), %r11         # row p
    xor     %eax, %eax                # j = 0
    mov     %rbx, %rdx
    shr     $2, %rdx                  # 4-wide blocks
    je      .Lswap_tail
.Lswap_vec:
    vmovups (%r10,%rax,8), %ymm1
    vmovups (%r11,%rax,8), %ymm2
    vmovups %ymm1, (%r11,%rax,8)
    vmovups %ymm2, (%r10,%rax,8)
    add     $4, %rax
    dec     %rdx
    jne     .Lswap_vec
    mov     %rbx, %rax
    and     $-4, %rax
.Lswap_tail:
    cmp     %rbx, %rax
    jge     .Lno_swap
    vmovsd  (%r10,%rax,8), %xmm1
    vmovsd  (%r11,%rax,8), %xmm2
    vmovsd  %xmm1, (%r11,%rax,8)
    vmovsd  %xmm2, (%r10,%rax,8)
    inc     %rax
    jmp     .Lswap_tail
.Lno_swap:

    /* ---------- divide column below diagonal; eliminate ---------- */
    mov     %r14, %rax
    imul    %rbp, %rax
    lea     (%r12,%rax), %r10         # row k base
    lea     (%r10,%r14,8), %rcx       # &A[k][k] (after swap)
    vmovsd  (%rcx), %xmm0             # pivot value
    vxorps  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    je      .Lzero_col                # pivot == (±)0 -> skip this column

    mov     %r14, %r9                 # i = k
.Lelem:
    inc     %r9                       # rows i = k+1 .. n-1
    cmp     %rbx, %r9
    jge     .Lk_next
    mov     %r9, %rax
    imul    %rbp, %rax
    lea     (%r12,%rax), %r11         # row i base
    lea     (%r11,%r14,8), %rdi       # &A[i][k]
    vmovsd  (%rdi), %xmm3
    vdivsd  %xmm0, %xmm3, %xmm3       # f = A[i][k] / pivot
    vmovsd  %xmm3, (%rdi)             # store L entry in column k
    vbroadcastsd %xmm3, %ymm3         # broadcast f

    mov     %r14, %rcx
    inc     %rcx                      # j = k+1
    mov     %rbx, %rdx
    sub     %rcx, %rdx                # cnt = n - (k+1)
    shr     $2, %rdx                  # 4-wide blocks
    je      .Lrow_tail
.Lrow_vec:
    vmovups (%r10,%rcx,8), %ymm1      # row k, j..j+3
    vmulpd  %ymm3, %ymm1, %ymm1       # f * row_k
    vmovups (%r11,%rcx,8), %ymm2      # row i, j..j+3
    vsubpd  %ymm1, %ymm2, %ymm2       # row_i -= f * row_k
    vmovups %ymm2, (%r11,%rcx,8)
    add     $4, %rcx
    dec     %rdx
    jne     .Lrow_vec
.Lrow_tail:
    cmp     %rbx, %rcx
    jge     .Lelem
    vmovsd  (%r10,%rcx,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%r11,%rcx,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rcx,8)
    inc     %rcx
    jmp     .Lrow_tail

.Lzero_col:
    cmp     $-1, %r15                 # remember first zero-pivot column
    jne     .Lk_next
    mov     %r14, %r15
.Lk_next:
    inc     %r14
    jmp     .Lk_loop

.Ldone:
    lea     1(%r15), %rax             # -1 -> 0, else zero_col + 1
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
.Lfe:
    .size   lu, .Lfe-lu

    .section .rodata
    .p2align 3
.Labs:
    .quad   0x7fffffffffffffff        # clears the sign bit of a double
