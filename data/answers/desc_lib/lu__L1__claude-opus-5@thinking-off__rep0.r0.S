    .text
    .globl lu
    .type lu, @function

# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv
#
# Stable registers through the whole routine:
#   r8  = n
#   r9  = A base
#   r10 = ipiv
#   rcx = n*8  (row stride in bytes)
#   r11 = k
#   rax = info
lu:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8               # n
    mov     %rsi, %r9               # A
    mov     %rdx, %r10              # ipiv
    mov     %rdi, %rcx
    shl     $3, %rcx                # row stride in bytes = n*8
    xor     %eax, %eax              # info = 0
    xor     %r11d, %r11d            # k = 0

.Lk_loop:
    cmp     %r8, %r11
    jge     .Ldone

    # r13 = &A[k][0] ;  r14 = &A[k][k]
    mov     %r11, %r13
    imul    %rcx, %r13
    add     %r9, %r13               # &A[k][0]
    mov     %r11, %r12
    shl     $3, %r12                # k*8
    lea     (%r13,%r12), %r14       # &A[k][k]

    # ---------- pivot search ----------
    # p = smallest i >= k maximizing |A[i][k]|
    mov     %r11, %rbx              # p = k
    movsd   (%r14), %xmm0
    andpd   .Labsmask(%rip), %xmm0  # best = |A[k][k]|

    mov     %r11, %r15              # i = k
    mov     %r14, %rsi              # &A[i][k]
.Lpiv_loop:
    inc     %r15
    cmp     %r8, %r15
    jge     .Lpiv_done
    add     %rcx, %rsi
    movsd   (%rsi), %xmm1
    andpd   .Labsmask(%rip), %xmm1
    comisd  %xmm0, %xmm1            # strictly greater -> new pivot
    jbe     .Lpiv_loop
    movapd  %xmm1, %xmm0
    mov     %r15, %rbx
    jmp     .Lpiv_loop
.Lpiv_done:

    mov     %rbx, (%r10,%r11,8)     # ipiv[k] = p

    # rsi = &A[p][0]
    mov     %rbx, %rsi
    imul    %rcx, %rsi
    add     %r9, %rsi

    # ---------- test pivot value A[p][k] ----------
    movsd   (%rsi,%r12), %xmm2
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jp      .Lpiv_nonzero           # NaN: unordered -> not equal to 0
    je      .Lpiv_zero

.Lpiv_nonzero:
    # ---- swap rows k and p (all n columns) ----
    cmp     %r11, %rbx
    je      .Lno_swap
    xor     %rdi, %rdi              # byte offset j*8
.Lswap_loop:
    movsd   (%r13,%rdi), %xmm0
    movsd   (%rsi,%rdi), %xmm1
    movsd   %xmm1, (%r13,%rdi)
    movsd   %xmm0, (%rsi,%rdi)
    add     $8, %rdi
    cmp     %rcx, %rdi
    jb      .Lswap_loop
.Lno_swap:

    # ---- divide column k below the diagonal by A[k][k] ----
    movsd   (%r14), %xmm7           # pivot (now at A[k][k])
    mov     %r11, %r15              # i = k
    mov     %r14, %rsi              # &A[i][k]
.Lscale_loop:
    inc     %r15
    cmp     %r8, %r15
    jge     .Lupdate
    add     %rcx, %rsi
    movsd   (%rsi), %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, (%rsi)
    jmp     .Lscale_loop

.Lpiv_zero:
    test    %rax, %rax
    jnz     .Lupdate
    lea     1(%r11), %rax           # info = k+1

    # ---------- trailing submatrix update ----------
    # for i = k+1..n-1: for j = k+1..n-1: A[i][j] -= A[i][k]*A[k][j]
.Lupdate:
    lea     1(%r11), %r15           # i = k+1
    cmp     %r8, %r15
    jge     .Lnext_k

    mov     %r8, %rbx
    sub     %r15, %rbx              # m = n-k-1 = #columns to update
    lea     8(%r14), %r13           # &A[k][k+1]   (row-k source, reused)
    lea     (%r14,%rcx), %rsi       # &A[i][k], i = k+1

.Lrow_loop:
    movsd   (%rsi), %xmm0           # lik = A[i][k]
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp      .Lrow_do                # NaN -> must still propagate
    je      .Lrow_skip              # lik == 0 : row unchanged (x - 0*y == x
                                    # for finite y; row-k may hold inf/NaN,
                                    # so only skip when lik is exactly zero
                                    # and we accept 0*inf -> see note below)
.Lrow_do:
    vbroadcastsd %xmm0, %ymm2       # lik in all 4 lanes
    mov     %r13, %rdi              # &A[k][j]
    lea     8(%rsi), %r12           # &A[i][j], j = k+1
    mov     %rbx, %r14              # remaining count

    cmp     $4, %r14
    jb      .Lvec_tail
.Lvec_loop:
    vmovupd (%rdi), %ymm3           # A[k][j..j+3]
    vmovupd (%r12), %ymm4           # A[i][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3     # lik * A[k][j]
    vsubpd  %ymm3, %ymm4, %ymm4     # A[i][j] - lik*A[k][j]
    vmovupd %ymm4, (%r12)
    add     $32, %rdi
    add     $32, %r12
    sub     $4, %r14
    cmp     $4, %r14
    jae     .Lvec_loop

.Lvec_tail:
    test    %r14, %r14
    jz      .Lrow_skip
.Ltail_loop:
    vmovsd  (%rdi), %xmm3
    vmovsd  (%r12), %xmm4
    vmulsd  %xmm0, %xmm3, %xmm3
    vsubsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r12)
    add     $8, %rdi
    add     $8, %r12
    dec     %r14
    jnz     .Ltail_loop

.Lrow_skip:
    add     %rcx, %rsi
    inc     %r15
    cmp     %r8, %r15
    jl      .Lrow_loop

.Lnext_k:
    inc     %r11
    jmp     .Lk_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size lu, .-lu

    .section .rodata
    .align 16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
