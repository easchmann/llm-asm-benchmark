    .text
    .globl lu
    .type lu, @function

# long lu(long n, double *A, long *ipiv)
# rdi = n, rsi = A, rdx = ipiv
#
# Persistent registers:
#   r12 = n, r13 = A, r14 = ipiv, r15 = info, rbx = k, r9 = row stride (n*8)
#   xmm15 = 0x7fff...ffff (absolute-value mask)

lu:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12                 # n
    mov  %rsi, %r13                 # A
    mov  %rdx, %r14                 # ipiv
    xor  %r15, %r15                 # info = 0

    mov  %r12, %r9
    shl  $3, %r9                    # row stride in bytes

    movabs $0x7fffffffffffffff, %rax
    movq %rax, %xmm15               # abs mask

    xor  %ebx, %ebx                 # k = 0

.Lk_loop:
    # r8 = &A[k][k]
    mov  %rbx, %rax
    imul %r9, %rax
    lea  (%rax,%rbx,8), %rax
    lea  (%r13,%rax), %r8

    # ---- pivot search over column k, rows k..n-1 ----
    movsd (%r8), %xmm0
    andpd %xmm15, %xmm0             # maxv = |A[k][k]|
    mov  %rbx, %r10                 # piv = k
    mov  %rbx, %rcx                 # i = k
    mov  %r8, %rsi                  # rsi = &A[i][k]

.Lpiv_loop:
    inc  %rcx
    cmp  %r12, %rcx
    jge  .Lpiv_done
    add  %r9, %rsi
    movsd (%rsi), %xmm1
    andpd %xmm15, %xmm1
    ucomisd %xmm0, %xmm1            # xmm1 vs xmm0; "ja" => strictly greater
    jbe  .Lpiv_loop
    movapd %xmm1, %xmm0
    mov  %rcx, %r10
    jmp  .Lpiv_loop

.Lpiv_done:
    mov  %r10, (%r14,%rbx,8)       # ipiv[k] = piv

    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0            # compare maxv with 0
    jne  .Lnonzero
    jp   .Lnonzero

    # zero pivot: no interchange needed (piv == k), no elimination
    test %r15, %r15
    jnz  .Lnext_k
    lea  1(%rbx), %r15              # info = k+1 (first occurrence only)
    jmp  .Lnext_k

.Lnonzero:
    # ---- interchange rows k and piv (full rows) ----
    cmp  %rbx, %r10
    je   .Lnoswap

    mov  %rbx, %rax
    imul %r9, %rax
    lea  (%r13,%rax), %rdi          # row k
    mov  %r10, %rax
    imul %r9, %rax
    lea  (%r13,%rax), %rsi          # row piv
    mov  %r12, %rcx
.Lswap_loop:
    mov  (%rdi), %rax
    mov  (%rsi), %rdx
    mov  %rdx, (%rdi)
    mov  %rax, (%rsi)
    add  $8, %rdi
    add  $8, %rsi
    dec  %rcx
    jnz  .Lswap_loop

.Lnoswap:
    # m = n - k - 1 columns/rows to update
    mov  %r12, %r11
    sub  %rbx, %r11
    dec  %r11
    jle  .Lnext_k

    movsd (%r8), %xmm0              # pivot d = A[k][k]
    lea  (%r8,%r9), %rdi            # rdi = &A[k+1][k]
    mov  %r11, %rcx                 # rows remaining = m

.Lrow_loop:
    movsd (%rdi), %xmm1
    divsd %xmm0, %xmm1              # l = A[i][k] / d
    movsd %xmm1, (%rdi)             # store L entry
    unpcklpd %xmm1, %xmm1           # broadcast l to both lanes

    lea  8(%rdi), %rsi              # &A[i][k+1]
    lea  8(%r8), %rdx               # &A[k][k+1]
    mov  %r11, %rax                 # columns remaining = m

    cmp  $2, %rax
    jb   .Ltail
.Lvec:
    movupd (%rdx), %xmm3
    mulpd %xmm1, %xmm3
    movupd (%rsi), %xmm4
    subpd %xmm3, %xmm4
    movupd %xmm4, (%rsi)
    add  $16, %rsi
    add  $16, %rdx
    sub  $2, %rax
    cmp  $2, %rax
    jae  .Lvec
.Ltail:
    test %rax, %rax
    jz   .Lrow_next
    movsd (%rdx), %xmm3
    mulsd %xmm1, %xmm3
    movsd (%rsi), %xmm4
    subsd %xmm3, %xmm4
    movsd %xmm4, (%rsi)

.Lrow_next:
    add  %r9, %rdi
    dec  %rcx
    jnz  .Lrow_loop

.Lnext_k:
    inc  %rbx
    cmp  %r12, %rbx
    jl   .Lk_loop

    mov  %r15, %rax                 # return info

    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size lu, .-lu

    .section .note.GNU-stack,"",@progbits
