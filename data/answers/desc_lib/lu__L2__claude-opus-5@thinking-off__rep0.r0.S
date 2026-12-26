    .text
    .globl lu
    .type lu, @function

# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv
#
# Gaussian elimination with partial pivoting, in place: P*A = L*U, where the
# permutation applies the interchanges k <-> ipiv[k] for k = 0..n-1 in order.
# On return A_ij = L_ij for i > j (unit diagonal implied), A_ij = U_ij for
# i <= j.  Returns 0, or k+1 for the first step k whose pivot was exactly 0.
#
# Live across the whole k-loop:
#   r8  = n        r9  = A base      r10 = ipiv
#   rbx = n*8 (row stride in bytes)
#   r11 = k        rax = return value
#   ymm15 = fabs mask                xmm14 = 1.0
# rdx is free scratch once ipiv has been copied into r10.

lu:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8                   # n
    mov     %rsi, %r9                   # A
    mov     %rdx, %r10                  # ipiv
    xor     %eax, %eax                  # return 0 unless a pivot is zero
    xor     %r11d, %r11d                # k = 0
    lea     0(,%r8,8), %rbx             # row stride = n*8

    vmovapd .Labsmask(%rip), %ymm15
    vmovsd  .Lone(%rip), %xmm14

.Lkloop:
    cmp     %r8, %r11
    jge     .Ldone

    mov     %r11, %rcx
    imul    %rbx, %rcx
    lea     (%r9,%rcx), %r12            # r12 = &A[k][0]
    lea     (%r12,%r11,8), %r13         # r13 = &A[k][k]

    # ---------- pivot search: smallest i >= k maximising |A[i][k]| ----------
    mov     %r11, %r14                  # p = k
    vmovsd  (%r13), %xmm0
    vandpd  %xmm15, %xmm0, %xmm0        # best = |A[k][k]|
    mov     %r11, %rcx                  # i = k
    mov     %r13, %rsi                  # rsi = &A[i][k]
.Lpivscan:
    inc     %rcx
    cmp     %r8, %rcx
    jge     .Lpivdone
    add     %rbx, %rsi
    vmovsd  (%rsi), %xmm1
    vandpd  %xmm15, %xmm1, %xmm1
    vcomisd %xmm0, %xmm1                # strictly greater only, so ties keep
    jbe     .Lpivscan                   # the smallest row index
    vmovapd %xmm1, %xmm0
    mov     %rcx, %r14
    jmp     .Lpivscan
.Lpivdone:
    mov     %r14, (%r10,%r11,8)         # ipiv[k] = p

    # ---------- interchange rows k and p across all n columns ----------
    cmp     %r11, %r14
    je      .Lnoswap
    mov     %r14, %rcx
    imul    %rbx, %rcx
    lea     (%r9,%rcx), %r15            # &A[p][0]
    mov     %r8, %rdi
    and     $-4, %rdi                   # 4-wide bound
    xor     %rcx, %rcx                  # j = 0
.Lswap4:
    cmp     %rdi, %rcx
    jge     .Lswap1
    vmovupd (%r12,%rcx,8), %ymm0
    vmovupd (%r15,%rcx,8), %ymm1
    vmovupd %ymm1, (%r12,%rcx,8)
    vmovupd %ymm0, (%r15,%rcx,8)
    add     $4, %rcx
    jmp     .Lswap4
.Lswap1:
    cmp     %r8, %rcx
    jge     .Lnoswap
    vmovsd  (%r12,%rcx,8), %xmm0
    vmovsd  (%r15,%rcx,8), %xmm1
    vmovsd  %xmm1, (%r12,%rcx,8)
    vmovsd  %xmm0, (%r15,%rcx,8)
    inc     %rcx
    jmp     .Lswap1
.Lnoswap:

    # ---------- zero pivot: record first k+1, skip scale and update ----------
    vmovsd  (%r13), %xmm0               # pivot = A[k][k] after the swap
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    jp      .Lnonzero                   # NaN counts as nonzero
    jne     .Lnonzero
    test    %rax, %rax
    jnz     .Lnextk
    lea     1(%r11), %rax
    jmp     .Lnextk

.Lnonzero:
    lea     1(%r11), %rdx               # rdx = k+1
    cmp     %r8, %rdx
    jge     .Lnextk                     # k is the last row: nothing below

    vdivsd  %xmm0, %xmm14, %xmm2        # recip = 1.0 / pivot

    lea     0(,%rdx,8), %rsi            # rsi = (k+1)*8, byte offset of tail
    lea     (%r12,%rsi), %r13           # r13 = &A[k][k+1]  (read-only source)

    mov     %r8, %rdx
    sub     %r11, %rdx
    dec     %rdx                        # rdx = m = n-k-1 trailing columns
    mov     %rdx, %r14
    and     $-4, %r14                   # r14 = m & ~3, vector bound

    mov     %r8, %r15
    sub     %r11, %r15
    imul    %rbx, %r15
    add     %r12, %r15                  # r15 = &A[n][0], loop sentinel
    add     %rbx, %r12                  # r12 = &A[k+1][0], current row

.Lirow:
    vmovsd  (%r12,%r11,8), %xmm3        # A[i][k]
    vmulsd  %xmm2, %xmm3, %xmm3         # l = A[i][k] / pivot
    vmovsd  %xmm3, (%r12,%r11,8)        # store the multiplier into L
    vbroadcastsd %xmm3, %ymm4

    lea     (%r12,%rsi), %rdi           # rdi = &A[i][k+1], destination row
    xor     %rcx, %rcx                  # j = 0
.Lupd4:
    cmp     %r14, %rcx
    jge     .Lupd1
    vmovupd (%r13,%rcx,8), %ymm5        # A[k][k+1+j ..]
    vmovupd (%rdi,%rcx,8), %ymm6        # A[i][k+1+j ..]
    vmulpd  %ymm4, %ymm5, %ymm5         # l * A[k][..]
    vsubpd  %ymm5, %ymm6, %ymm6         # A[i][..] - l*A[k][..]
    vmovupd %ymm6, (%rdi,%rcx,8)
    add     $4, %rcx
    jmp     .Lupd4
.Lupd1:
    cmp     %rdx, %rcx                  # scalar tail over j < m
    jge     .Lupdend
    vmovsd  (%r13,%rcx,8), %xmm5
    vmovsd  (%rdi,%rcx,8), %xmm6
    vmulsd  %xmm4, %xmm5, %xmm5
    vsubsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rdi,%rcx,8)
    inc     %rcx
    jmp     .Lupd1
.Lupdend:
    add     %rbx, %r12                  # advance to the next row i
    cmp     %r15, %r12
    jl      .Lirow

.Lnextk:
    inc     %r11
    jmp     .Lkloop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   lu, .-lu

    .section .rodata
    .align  32
.Labsmask:
    .quad   0x7FFFFFFFFFFFFFFF
    .quad   0x7FFFFFFFFFFFFFFF
    .quad   0x7FFFFFFFFFFFFFFF
    .quad   0x7FFFFFFFFFFFFFFF
.Lone:
    .quad   0x3FF0000000000000
