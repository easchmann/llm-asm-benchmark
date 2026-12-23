# ----------------------------------------------------------------------------
# long lu(long n, double *A, long *ipiv)
#
# LU factorization with partial pivoting (row-major, 0-based indices).
# A[i][j] is A[i*n + j].  ipiv[k] receives the pivot row index for step k.
# Returns 0 on success, or k+1 of the first singular step.
#
# System V AMD64: n = rdi, A = rsi, ipiv = rdx, return in rax.
#
# Register allocation (callee-saved):
#   rbx = n      rbp = A     r12 = ipiv    r13 = info
#   r14 = k      r15 = p
# Caller-saved scratch: rax rcx rdx rsi rdi r8-r11, xmm0-4, ymm1-3
# ----------------------------------------------------------------------------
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

    mov     %rdi, %rbx              # rbx = n
    mov     %rsi, %rbp              # rbp = A
    mov     %rdx, %r12              # r12 = ipiv
    xor     %r13d, %r13d            # r13 = info = 0
    xor     %r14d, %r14d            # r14 = k = 0

.Louter:                            # ---- for (k = 0; k < n; k++) ----
    vmovdqa .Labsmask(%rip), %xmm2  # fabs bit mask
    mov     %r14, %r15              # p = k

    lea     1(%r14), %rsi           # i = k + 1
.Lpivot_search:                     # ---- find row with max |A[i][k]| ----
    cmp     %rbx, %rsi
    jge     .Lpivot_found
    mov     %rsi, %rax
    imul    %rbx, %rax
    add     %r14, %rax              # rax = i*n + k
    vmovsd  (%rbp,%rax,8), %xmm0
    vandpd  %xmm2, %xmm0, %xmm0     # |A[i*n+k]|
    mov     %r15, %rcx
    imul    %rbx, %rcx
    add     %r14, %rcx              # rcx = p*n + k
    vmovsd  (%rbp,%rcx,8), %xmm1
    vandpd  %xmm2, %xmm1, %xmm1     # |A[p*n+k]|
    comisd  %xmm1, %xmm0            # |A[i*n+k]| > |A[p*n+k]| ?
    jbe     .Lpivot_next            # (NaN -> not above -> keep current p)
    mov     %rsi, %r15              # p = i
.Lpivot_next:
    inc     %rsi
    jmp     .Lpivot_search

.Lpivot_found:
    mov     %r15, (%r12,%r14,8)     # ipiv[k] = p

    mov     %r15, %rax
    imul    %rbx, %rax
    add     %r14, %rax              # rax = p*n + k
    vmovsd  (%rbp,%rax,8), %xmm0    # A[p*n+k]
    vxorpd  %xmm1, %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jp      .Lnonzero_pivot         # NaN: unordered -> C treats as != 0.0
    jne     .Lnonzero_pivot
                                    # pivot is (+/-)0.0
    test    %r13, %r13
    jne     .Lupdate
    lea     1(%r14), %r13           # if (!info) info = k + 1
    jmp     .Lupdate

.Lnonzero_pivot:                    # ---- swap rows k and p if p != k ----
    cmp     %r14, %r15
    je      .Lno_swap
    mov     %r15, %rdi
    imul    %rbx, %rdi              # rdi = p*n
    mov     %r14, %rsi
    imul    %rbx, %rsi              # rsi = k*n
    xor     %edx, %edx              # j = 0
.Lswap_loop:
    cmp     %rbx, %rdx
    jge     .Lswap_done
    mov     %rsi, %rcx
    add     %rdx, %rcx              # rcx = k*n + j
    mov     %rdi, %r8
    add     %rdx, %r8               # r8  = p*n + j
    vmovsd  (%rbp,%rcx,8), %xmm0
    vmovsd  (%rbp,%r8,8), %xmm1
    vmovsd  %xmm1, (%rbp,%rcx,8)
    vmovsd  %xmm0, (%rbp,%r8,8)
    inc     %rdx
    jmp     .Lswap_loop
.Lswap_done:
.Lno_swap:
                                    # ---- divide pivot column by the pivot ----
    mov     %r14, %rax
    imul    %rbx, %rax
    add     %r14, %rax              # rax = k*n + k
    vmovsd  (%rbp,%rax,8), %xmm4    # pivot value A[k*n+k]
    lea     1(%r14), %rsi           # i = k + 1
.Lcolumn_loop:
    cmp     %rbx, %rsi
    jge     .Lupdate
    mov     %rsi, %rax
    imul    %rbx, %rax
    add     %r14, %rax              # rax = i*n + k
    vmovsd  (%rbp,%rax,8), %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0     # A[i*n+k] /= A[k*n+k]
    vmovsd  %xmm0, (%rbp,%rax,8)
    inc     %rsi
    jmp     .Lcolumn_loop

.Lupdate:                           # ---- rank-1 update of trailing submatrix ----
    mov     %r14, %rcx
    imul    %rbx, %rcx              # rcx = k*n  (constant for this k)
    lea     1(%r14), %rsi           # i = k + 1
.Lrow_loop:
    cmp     %rbx, %rsi
    jge     .Lnext_k
    mov     %rsi, %rax
    imul    %rbx, %rax
    add     %r14, %rax              # rax = i*n + k
    vmovsd  (%rbp,%rax,8), %xmm0    # f = A[i*n+k] (fixed for the whole row)
    vbroadcastsd %xmm0, %ymm1
    mov     %rsi, %rdi
    imul    %rbx, %rdi              # rdi = i*n
    lea     1(%r14), %r8            # j = k + 1
    mov     %r8, %r10               # vector limit
    mov     %rbx, %r9
    sub     %r8, %r9                # m = n - (k+1)
    and     $-4, %r9                # round m down to multiple of 4
    add     %r9, %r10               # r10 = k+1 + 4*(m/4)
.Lvec_loop:                         # 4 doubles per iteration (AVX, unaligned)
    cmp     %r10, %r8
    jge     .Lscalar_loop
    lea     (%rcx,%r8), %rax        # k*n + j
    vmovupd (%rbp,%rax,8), %ymm2    # A[k*n+j .. j+3]
    lea     (%rdi,%r8), %r11        # i*n + j
    vmovupd (%rbp,%r11,8), %ymm3    # A[i*n+j .. j+3]
    vmulpd  %ymm1, %ymm2, %ymm2     # f * A[k*n+j]
    vsubpd  %ymm2, %ymm3, %ymm3     # A[i*n+j] - f*A[k*n+j]
    vmovupd %ymm3, (%rbp,%r11,8)
    add     $4, %r8
    jmp     .Lvec_loop
.Lscalar_loop:                      # scalar tail (up to 3 remaining columns)
    cmp     %rbx, %r8
    jge     .Lnext_row
    lea     (%rcx,%r8), %rax
    vmovsd  (%rbp,%rax,8), %xmm2    # A[k*n+j]
    lea     (%rdi,%r8), %r11
    vmovsd  (%rbp,%r11,8), %xmm3    # A[i*n+j]
    vmulsd  %xmm0, %xmm2, %xmm2     # f * A[k*n+j]
    vsubsd  %xmm2, %xmm3, %xmm3     # A[i*n+j] -= ...
    vmovsd  %xmm3, (%rbp,%r11,8)
    inc     %r8
    jmp     .Lscalar_loop
.Lnext_row:
    inc     %rsi
    jmp     .Lrow_loop

.Lnext_k:
    inc     %r14
    cmp     %rbx, %r14
    jl      .Louter

    mov     %r13, %rax              # return info
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.Lend:
    .size   lu, .Lend-lu

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF        # bit mask for fabs() on double pairs
    .quad 0x7FFFFFFFFFFFFFFF
