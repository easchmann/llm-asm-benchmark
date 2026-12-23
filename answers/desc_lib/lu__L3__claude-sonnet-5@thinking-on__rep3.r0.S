# long lu(long n, double *A, long *ipiv)
#
# LU factorisation with partial pivoting, in place.
#
# Register usage:
#   r12 = n
#   r13 = A
#   r14 = ipiv
#   r15 = result (first zero-pivot column + 1, or 0)
#   rbx = k (current column)
#   r10 = row stride in bytes (n*8)
#
# All other general purpose registers are used as scratch within
# each iteration.

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .globl lu
    .type lu,@function
lu:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          # n
    mov %rsi, %r13          # A
    mov %rdx, %r14          # ipiv
    xor %r15, %r15          # result = 0

    lea 0(,%r12,8), %r10    # r10 = n*8 (row stride in bytes)

    xor %rbx, %rbx          # k = 0

.Louter:
    cmp %r12, %rbx
    jge .Ldone

    # ---- find pivot row p in column k, rows k..n-1 ----
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13,%rax,8), %r9  # &A[k][k]
    movsd (%r9), %xmm0
    andpd .Labsmask(%rip), %xmm0   # xmm0 = fabs(A[k][k])
    mov %rbx, %rcx           # p = k
    lea 1(%rbx), %rdx        # i = k+1
    mov %r9, %r8

.Lpivot_loop:
    cmp %r12, %rdx
    jge .Lpivot_done
    add %r10, %r8
    movsd (%r8), %xmm1
    andpd .Labsmask(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    jbe .Lpivot_next
    movsd %xmm1, %xmm0
    mov %rdx, %rcx
.Lpivot_next:
    inc %rdx
    jmp .Lpivot_loop

.Lpivot_done:
    mov %rcx, (%r14,%rbx,8)   # ipiv[k] = p

    # ---- swap rows k and p (full length n) ----
    mov %rbx, %rax
    imul %r12, %rax
    lea (%r13,%rax,8), %rsi    # rowK pointer
    mov %rcx, %rax
    imul %r12, %rax
    lea (%r13,%rax,8), %rdi    # rowP pointer

    xor %rax, %rax
.Lswap_loop:
    mov %r10, %rcx
    sub %rax, %rcx
    cmp $32, %rcx
    jl .Lswap_tail
    vmovupd (%rsi,%rax), %ymm2
    vmovupd (%rdi,%rax), %ymm3
    vmovupd %ymm3, (%rsi,%rax)
    vmovupd %ymm2, (%rdi,%rax)
    add $32, %rax
    jmp .Lswap_loop
.Lswap_tail:
    cmp %r10, %rax
    jge .Lswap_done
    movsd (%rsi,%rax), %xmm2
    movsd (%rdi,%rax), %xmm3
    movsd %xmm3, (%rsi,%rax)
    movsd %xmm2, (%rdi,%rax)
    add $8, %rax
    jmp .Lswap_tail
.Lswap_done:

    # ---- check diagonal (post-swap) for zero ----
    lea (%rsi,%rbx,8), %r8
    movsd (%r8), %xmm0
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    je .Lzero

    # ---- elimination: rows i = k+1 .. n-1 ----
    mov %r12, %rcx
    sub %rbx, %rcx
    dec %rcx                 # rcx = n - k - 1 (rows to process)
    jle .Lnext_k
    lea (%rsi,%r10), %r9      # row pointer for i = k+1

.Lelim_i_loop:
    test %rcx, %rcx
    jz .Lnext_k
    lea (%r9,%rbx,8), %r8    # &A[i][k]
    movsd (%r8), %xmm1
    divsd %xmm0, %xmm1       # factor = A[i][k] / diag
    movsd %xmm1, (%r8)       # store L factor
    vbroadcastsd %xmm1, %ymm1

    lea 8(%r8), %rdx                  # &A[i][k+1]
    lea 8(%rsi,%rbx,8), %rax          # &A[k][k+1]
    mov %r12, %r11
    sub %rbx, %r11
    dec %r11                          # columns remaining

.Lelim_j_loop:
    cmp $4, %r11
    jl .Lelim_j_tail
    vmovupd (%rax), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd %ymm1, %ymm2, %ymm4
    vsubpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    add $32, %rax
    add $32, %rdx
    sub $4, %r11
    jmp .Lelim_j_loop

.Lelim_j_tail:
    test %r11, %r11
    jz .Lelim_j_done
    movsd (%rax), %xmm2
    movsd (%rdx), %xmm3
    mulsd %xmm1, %xmm2
    subsd %xmm2, %xmm3
    movsd %xmm3, (%rdx)
    add $8, %rax
    add $8, %rdx
    dec %r11
    jmp .Lelim_j_tail

.Lelim_j_done:
    add %r10, %r9
    dec %rcx
    jmp .Lelim_i_loop

.Lzero:
    test %r15, %r15
    jnz .Lnext_k
    lea 1(%rbx), %r15
    jmp .Lnext_k

.Lnext_k:
    inc %rbx
    jmp .Louter

.Ldone:
    mov %r15, %rax

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size lu, .-lu
