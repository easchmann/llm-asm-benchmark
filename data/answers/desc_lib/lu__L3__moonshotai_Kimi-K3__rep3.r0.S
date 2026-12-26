# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv, returns rax
# In-place LU factorisation with partial pivoting (row-major n x n matrix).
# No external calls. Uses AVX/AVX2 only.

    .text
    .globl  lu
    .type   lu, @function
lu:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              # r12 = n
    mov     %rsi, %r13              # r13 = A
    mov     %rdx, %r14              # r14 = ipiv
    xor     %ebx, %ebx              # rbx = result = 0 (none found yet)
    xor     %r15d, %r15d            # r15 = k = 0
    lea     (,%r12,8), %r8          # r8  = n*8 (row stride in bytes)

    vmovdqa .Labsmask(%rip), %xmm6  # |x| mask for vandpd

.Lk_loop:
    cmp     %r12, %r15
    jge     .Ldone

    # r9 = &A[k*n]
    mov     %r15, %r9
    imul    %r8, %r9
    add     %r13, %r9

    # ---- pivot search: max = |A[k*n+k]|, p = k ----
    vmovsd  (%r9,%r15,8), %xmm0
    vandpd  %xmm6, %xmm0, %xmm0     # max = |diag|
    mov     %r15, %rbp              # p = k
    lea     1(%r15), %r10           # i = k+1
    cmp     %r12, %r10
    jge     .Lsearch_done
    lea     (%r9,%r15,8), %rdx
    add     %r8, %rdx               # rdx = &A[(k+1)*n + k]
.Lsearch_loop:
    vmovsd  (%rdx), %xmm1
    vandpd  %xmm6, %xmm1, %xmm1     # v = |A[i*n+k]|
    vucomisd %xmm0, %xmm1           # compare v : max
    jbe     .Lsearch_next           # v <= max: keep first occurrence
    vmovapd %xmm1, %xmm0
    mov     %r10, %rbp
.Lsearch_next:
    add     %r8, %rdx
    inc     %r10
    cmp     %r12, %r10
    jl      .Lsearch_loop
.Lsearch_done:

    mov     %rbp, (%r14,%r15,8)     # ipiv[k] = p

    vxorpd  %xmm7, %xmm7, %xmm7
    vucomisd %xmm7, %xmm0
    je      .Lzero_column           # largest entry is zero

    # ---- swap rows k and p over full length ----
    cmp     %rbp, %r15
    je      .Lafter_swap
    mov     %r9, %rdi               # &A[k*n]
    mov     %rbp, %rsi
    imul    %r8, %rsi
    add     %r13, %rsi              # &A[p*n]
    mov     %r12, %rcx
    mov     %rcx, %rax
    shr     $2, %rax
    jz      .Lswap_tail
.Lswap_vec:
    vmovupd (%rdi), %ymm0
    vmovupd (%rsi), %ymm1
    vmovupd %ymm0, (%rsi)
    vmovupd %ymm1, (%rdi)
    add     $32, %rdi
    add     $32, %rsi
    dec     %rax
    jnz     .Lswap_vec
.Lswap_tail:
    and     $3, %rcx
    jz      .Lafter_swap
.Lswap_scalar:
    vmovsd  (%rdi), %xmm0
    vmovsd  (%rsi), %xmm1
    vmovsd  %xmm0, (%rsi)
    vmovsd  %xmm1, (%rdi)
    add     $8, %rdi
    add     $8, %rsi
    dec     %rcx
    jnz     .Lswap_scalar
.Lafter_swap:

    # ---- divide below diagonal and update trailing submatrix ----
    vmovsd  (%r9,%r15,8), %xmm2     # d = A[k*n+k] (after swap)
    lea     1(%r15), %r10           # i = k+1
    cmp     %r12, %r10
    jge     .Lnext_k                # no rows below
    mov     %r12, %r11
    sub     %r10, %r11              # m = n-(k+1) columns to update
    lea     8(%r9,%r15,8), %rdi     # src seg: &A[k*n + k+1]
    lea     (%r9,%r8), %rsi
    lea     (%rsi,%r15,8), %rsi     # dst col: &A[(k+1)*n + k]
.Lrow_loop:
    vmovsd  (%rsi), %xmm3
    vdivsd  %xmm2, %xmm3, %xmm3     # q = A[i*n+k] / d
    vmovsd  %xmm3, (%rsi)           # A[i*n+k] = q
    vbroadcastsd %xmm3, %ymm4
    lea     8(%rsi), %rdx           # dst seg: &A[i*n + k+1]
    mov     %rdi, %rcx              # src seg: &A[k*n + k+1]
    mov     %r11, %rax
    shr     $2, %rax
    jz      .Lupd_tail
.Lupd_vec:
    vmovupd (%rdx), %ymm0
    vmovupd (%rcx), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    add     $32, %rdx
    add     $32, %rcx
    dec     %rax
    jnz     .Lupd_vec
.Lupd_tail:
    mov     %r11, %rax
    and     $3, %rax
    jz      .Lrow_next
.Lupd_scalar:
    vmovsd  (%rdx), %xmm0
    vmovsd  (%rcx), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    add     $8, %rdx
    add     $8, %rcx
    dec     %rax
    jnz     .Lupd_scalar
.Lrow_next:
    add     %r8, %rsi               # next row's &A[i*n+k]
    inc     %r10
    cmp     %r12, %r10
    jl      .Lrow_loop
    jmp     .Lnext_k

.Lzero_column:
    test    %rbx, %rbx
    jnz     .Lnext_k
    lea     1(%r15), %rbx           # remember k+1 of first zero column

.Lnext_k:
    inc     %r15
    jmp     .Lk_loop

.Ldone:
    mov     %rbx, %rax
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   lu, .-lu

    .section .rodata
    .p2align 4
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
