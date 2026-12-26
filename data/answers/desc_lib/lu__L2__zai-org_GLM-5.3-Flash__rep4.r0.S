/*
 * long lu(long n, double *A, long *ipiv)
 *
 * In-place LU factorization with partial pivoting:
 *   PA = LU, L unit lower triangular, U upper triangular.
 * A is n x n row-major; on return A[i][j] = L[i][j] for i > j,
 * A[i][j] = U[i][j] for i <= j.  ipiv[k] = pivot row chosen at
 * step k.  Returns (first zero-pivot step k)+1, or 0 if none.
 *
 * GNU assembler, AT&T syntax, x86-64 SysV.  Uses AVX/AVX2 + SSE2
 * scalar ops (VEX-encoded).  No calls.
 *
 * Persistent registers:
 *   r12 = n
 *   r13 = A
 *   r14 = ipiv
 *   rdi = row stride in bytes (8*n)
 *   rbx = k (current elimination step)
 *   rbp = (first zero-pivot step)+1, or 0 if none
 */

    .section .rodata.cst16,"a",@progbits
    .balign 16
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .globl lu
    .type  lu, @function
lu:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12                # n
    mov    %rsi, %r13                # A
    mov    %rdx, %r14                # ipiv
    mov    %r12, %rdi
    shl    $3, %rdi                  # stride in bytes = 8*n
    xor    %ebp, %ebp                # result = 0
    xor    %ebx, %ebx                # k = 0

.Louter:
    /* ---------- pivot search: smallest i>=k with max |A[i][k]| ---------- */
    mov    %rbx, %rax                # rax = k*n + k (element offset)
    imul   %r12, %rax
    add    %rbx, %rax
    lea    (%r13,%rax,8), %r8        # r8 = &A[k][k]
    mov    %rbx, %r15                # best index = k
    vmovsd (%r8), %xmm0
    vandpd .Labs_mask(%rip), %xmm0, %xmm0     # |A[k][k]|

    mov    %r12, %rcx
    sub    %rbx, %rcx
    dec    %rcx                      # count = n-k-1 rows below
    jle    .Lsearch_done
    lea    (%r8,%rdi), %r9           # r9 = &A[k+1][k]
    lea    1(%rbx), %rdx             # rdx = i = k+1
.Lsearch_loop:
    vmovsd (%r9), %xmm1
    vandpd .Labs_mask(%rip), %xmm1, %xmm1     # |A[i][k]|
    vcomisd %xmm0, %xmm1               # compare cur with best
    jbe    .Lsearch_skip
    vmovsd %xmm1, %xmm0, %xmm0         # new best value
    mov    %rdx, %r15                 # new best index
.Lsearch_skip:
    add    %rdi, %r9
    inc    %rdx
    dec    %rcx
    jnz    .Lsearch_loop
.Lsearch_done:
    mov    %r15, (%r14,%rbx,8)        # ipiv[k] = best row

    /* ---------- swap full rows k and ipiv[k] ---------- */
    cmp    %rbx, %r15
    je     .Lno_swap
    mov    %r15, %rax
    imul   %rdi, %rax
    lea    (%r13,%rax), %r9           # row p
    mov    %rbx, %rax
    imul   %rdi, %rax
    lea    (%r13,%rax), %rsi          # row k
    mov    %r12, %rcx
.Lswap4:
    cmp    $4, %rcx
    jl     .Lswap2
    vmovupd (%rsi), %ymm0
    vmovupd (%r9), %ymm1
    vmovupd %ymm1, (%rsi)
    vmovupd %ymm0, (%r9)
    add    $32, %rsi
    add    $32, %r9
    sub    $4, %rcx
    jmp    .Lswap4
.Lswap2:
    cmp    $2, %rcx
    jl     .Lswap_tail
    vmovupd (%rsi), %xmm0
    vmovupd (%r9), %xmm1
    vmovupd %xmm1, (%rsi)
    vmovupd %xmm0, (%r9)
    add    $16, %rsi
    add    $16, %r9
    sub    $2, %rcx
    jmp    .Lswap2
.Lswap_tail:
    test   %rcx, %rcx
    jz     .Lno_swap
    vmovsd (%rsi), %xmm0
    vmovsd (%r9), %xmm1
    vmovsd %xmm1, (%rsi)
    vmovsd %xmm0, (%r9)
    add    $8, %rsi
    add    $8, %r9
    dec    %rcx
    jmp    .Lswap_tail
.Lno_swap:

    /* ---------- zero-pivot check ---------- */
    vxorpd %xmm4, %xmm4, %xmm4
    vmovsd (%r8), %xmm3                # pivot value (after swap)
    vcomisd %xmm4, %xmm3
    jne    .Lelim                      # pivot != 0 -> eliminate
    /* pivot == 0: no interchange, no division; record first failure */
    test   %rbp, %rbp
    jnz    .Lnext_k
    mov    %rbx, %rbp
    inc    %rbp                        # result = k+1
    jmp    .Lnext_k

    /* ---------- elimination ---------- */
.Lelim:
    mov    %r12, %rax
    sub    %rbx, %rax
    dec    %rax                        # rows below diagonal = n-k-1
    jle    .Lnext_k
    lea    (%r8,%rdi), %r10            # &A[k+1][k]
.Lrow:
    vmovsd (%r10), %xmm6
    vdivsd (%r8), %xmm6, %xmm6         # l = A[i][k] / pivot
    vmovsd %xmm6, (%r10)               # store multiplier
    vbroadcastsd (%r10), %ymm0         # broadcast l
    lea    8(%r8), %rsi                # &A[k][k+1]
    lea    8(%r10), %r9                # &A[i][k+1]
    mov    %r12, %rcx
    sub    %rbx, %rcx
    dec    %rcx                        # count = n-k-1
.Lvec4:
    cmp    $4, %rcx
    jl     .Lvec2
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1         # l * A[k][j..j+3]
    vmovupd (%r9), %ymm2
    vsubpd %ymm1, %ymm2, %ymm2         # A[i][j..] - (l * A[k][j..])
    vmovupd %ymm2, (%r9)
    add    $32, %rsi
    add    $32, %r9
    sub    $4, %rcx
    jmp    .Lvec4
.Lvec2:
    cmp    $2, %rcx
    jl     .Lvec1
    vmovupd (%rsi), %xmm1
    vmulpd %xmm0, %xmm1, %xmm1
    vmovupd (%r9), %xmm2
    vsubpd %xmm1, %xmm2, %xmm2
    vmovupd %xmm2, (%r9)
    add    $16, %rsi
    add    $16, %r9
    sub    $2, %rcx
    jmp    .Lvec2
.Lvec1:
    test   %rcx, %rcx
    jz     .Lrow_next
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r9), %xmm2
    vsubsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r9)
.Lrow_next:
    add    %rdi, %r10                  # next row below
    dec    %rax
    jnz    .Lrow

.Lnext_k:
    inc    %rbx
    cmp    %r12, %rbx
    jb     .Louter

    vzeroupper
    mov    %rbp, %rax
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size   lu, .-lu
