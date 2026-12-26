# long lu(long n, double *A, long *ipiv)
#
# Computes LU decomposition with partial pivoting, row-major n x n matrix A.
#
# Registers (System V AMD64):
#   rdi = n
#   rsi = A
#   rdx = ipiv
#
# Return: rax = info

.text
.globl lu
.type lu,@function

lu:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $8, %rsp        # keep stack 16-byte aligned (6 pushes = 48 bytes, +8 = 56... adjust)

    # n       -> r12
    # A       -> r13
    # ipiv    -> r14
    # info    -> r15
    mov     %rdi, %r12
    mov     %rsi, %r13
    mov     %rdx, %r14
    xor     %r15, %r15      # info = 0

    xor     %rbx, %rbx      # k = 0

.k_loop:
    cmp     %r12, %rbx
    jge     .done

    # find pivot p: smallest row i>=k with largest |A[i][k]|
    mov     %rbx, %rbp      # p = k
    mov     %rbx, %r8       # row index i = k
    # load A[k][k] as current best abs value
    mov     %rbx, %rax
    imul    %r12, %rax
    add     %rbx, %rax      # idx = k*n + k
    movsd   (%r13,%rax,8), %xmm0
    # abs
    movapd  %xmm0, %xmm1
    movq    $0x7FFFFFFFFFFFFFFF, %r9
    movq    %r9, %xmm2
    andpd   %xmm2, %xmm1    # xmm1 = best abs value

    mov     %rbx, %r9        # i = k+1 ... start loop
    inc     %r9
.pivot_loop:
    cmp     %r12, %r9
    jge     .pivot_done
    mov     %r9, %rax
    imul    %r12, %rax
    add     %rbx, %rax       # idx = i*n + k
    movsd   (%r13,%rax,8), %xmm3
    movapd  %xmm3, %xmm4
    andpd   %xmm2, %xmm4     # abs value
    ucomisd %xmm1, %xmm4
    jbe     .pivot_next
    movapd  %xmm4, %xmm1
    mov     %r9, %rbp
.pivot_next:
    inc     %r9
    jmp     .pivot_loop
.pivot_done:

    # ipiv[k] = p
    mov     %rbp, (%r14,%rbx,8)

    # check A[p][k] != 0
    mov     %rbp, %rax
    imul    %r12, %rax
    add     %rbx, %rax
    movsd   (%r13,%rax,8), %xmm0   # A[p][k]
    pxor    %xmm5, %xmm5
    ucomisd %xmm5, %xmm0
    je      .zero_pivot

    # swap rows k and p (if k != p)
    cmp     %rbx, %rbp
    je      .no_swap

    mov     %rbx, %r8
    imul    %r12, %r8        # k*n
    mov     %rbp, %r9
    imul    %r12, %r9        # p*n

    xor     %rcx, %rcx       # j = 0
.swap_loop:
    cmp     %r12, %rcx
    jge     .swap_done
    lea     (%r13,%r8,8), %rax
    lea     (%rax,%rcx,8), %rax     # &A[k*n+j]
    lea     (%r13,%r9,8), %rdx
    lea     (%rdx,%rcx,8), %rdx     # &A[p*n+j]
    movsd   (%rax), %xmm0
    movsd   (%rdx), %xmm1
    movsd   %xmm1, (%rax)
    movsd   %xmm0, (%rdx)
    inc     %rcx
    jmp     .swap_loop
.swap_done:
.no_swap:

    # divide A[i][k] by A[k][k] for i = k+1..n-1
    mov     %rbx, %rax
    imul    %r12, %rax
    add     %rbx, %rax
    movsd   (%r13,%rax,8), %xmm6    # A[k][k] (pivot value, now in row k after swap)

    mov     %rbx, %r9
    inc     %r9
.div_loop:
    cmp     %r12, %r9
    jge     .div_done
    mov     %r9, %rax
    imul    %r12, %rax
    add     %rbx, %rax
    movsd   (%r13,%rax,8), %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, (%r13,%rax,8)
    inc     %r9
    jmp     .div_loop
.div_done:

    jmp     .after_pivot_check

.zero_pivot:
    test    %r15, %r15
    jnz     .after_pivot_check
    lea     1(%rbx), %r15

.after_pivot_check:
    # Rank-1 update: for i=k+1..n-1, for j=k+1..n-1: A[i][j] -= A[i][k]*A[k][j]
    lea     1(%rbx), %r9          # i = k+1
.update_i_loop:
    cmp     %r12, %r9
    jge     .update_i_done

    # A[i][k]
    mov     %r9, %rax
    imul    %r12, %rax
    add     %rbx, %rax
    movsd   (%r13,%rax,8), %xmm7   # xmm7 = A[i][k], broadcast scalar

    # row base pointers
    mov     %r9, %r10
    imul    %r12, %r10
    lea     (%r13,%r10,8), %r10    # &A[i][0]

    mov     %rbx, %r11
    imul    %r12, %r11
    lea     (%r13,%r11,8), %r11    # &A[k][0]

    lea     1(%rbx), %rcx          # j = k+1
    # broadcast xmm7 into ymm for vector path
    vbroadcastsd %xmm7, %ymm8

.update_j_loop:
    mov     %r12, %rax
    sub     %rcx, %rax             # remaining = n - j
    cmp     $4, %rax
    jl      .update_j_scalar

    vmovupd (%r11,%rcx,8), %ymm0    # A[k][j..j+3]
    vmovupd (%r10,%rcx,8), %ymm1    # A[i][j..j+3]
    vmulpd  %ymm8, %ymm0, %ymm2
    vsubpd  %ymm2, %ymm1, %ymm3
    vmovupd %ymm3, (%r10,%rcx,8)
    add     $4, %rcx
    jmp     .update_j_loop

.update_j_scalar:
    cmp     %r12, %rcx
    jge     .update_j_done
    movsd   (%r11,%rcx,8), %xmm0
    movsd   (%r10,%rcx,8), %xmm1
    mulsd   %xmm7, %xmm0
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%rcx,8)
    inc     %rcx
    jmp     .update_j_scalar

.update_j_done:
    inc     %r9
    jmp     .update_i_loop

.update_i_done:
    inc     %rbx
    jmp     .k_loop

.done:
    mov     %r15, %rax
    vzeroupper
    add     $8, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size lu, .-lu
