# long lu(long n, double *A, long *ipiv)
# LU factorization with partial pivoting, row-major A.
# Matches C semantics exactly (IEEE double ops, no FMA).

    .text
    .globl lu
    .type lu, @function
lu:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp

    mov  %rdi, %r15                  # n
    mov  %rsi, %r13                  # A
    mov  %rdx, %r14                  # ipiv
    xor  %ebx, %ebx                  # k = 0
    xor  %ebp, %ebp                  # info = 0
    movapd absmask(%rip), %xmm4      # |x| mask

kloop:
    mov  %rbx, %r12                  # p = k
    lea  1(%rbx), %rcx               # i = k + 1
search_loop:
    cmp  %r15, %rcx
    jge  search_done
    mov  %rcx, %rax
    imul %r15, %rax
    add  %rbx, %rax                  # index i*n + k
    movsd (%r13,%rax,8), %xmm0
    andpd %xmm4, %xmm0               # fabs(A[i*n+k])
    mov  %r12, %rax
    imul %r15, %rax
    add  %rbx, %rax                  # index p*n + k
    movsd (%r13,%rax,8), %xmm1
    andpd %xmm4, %xmm1               # fabs(A[p*n+k])
    comisd %xmm1, %xmm0              # xmm0 > xmm1 ?
    jbe  search_next
    mov  %rcx, %r12                  # p = i
search_next:
    inc  %rcx
    jmp  search_loop
search_done:
    mov  %r12, (%r14,%rbx,8)         # ipiv[k] = p

    # check pivot A[p*n+k] != 0.0
    mov  %r12, %rax
    imul %r15, %rax
    add  %rbx, %rax
    movsd (%r13,%rax,8), %xmm0
    xorps %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    jp   nonzero                     # NaN != 0.0
    jne  nonzero

    # pivot == 0: if (!info) info = k + 1
    test %rbp, %rbp
    jnz  skip2
    lea  1(%rbx), %rbp
    jmp  skip2

nonzero:
    cmp  %rbx, %r12
    je   after_swap
    # swap rows k and p
    xor  %ecx, %ecx                  # j = 0
swap_loop:
    cmp  %r15, %rcx
    jge  after_swap
    mov  %rbx, %rax
    imul %r15, %rax
    add  %rcx, %rax                  # k*n + j
    mov  %r12, %rdi
    imul %r15, %rdi
    add  %rcx, %rdi                  # p*n + j
    movsd (%r13,%rax,8), %xmm0       # t
    movsd (%r13,%rdi,8), %xmm1
    movsd %xmm1, (%r13,%rax,8)
    movsd %xmm0, (%r13,%rdi,8)
    inc  %rcx
    jmp  swap_loop
after_swap:
    # for i = k+1..n-1: A[i*n+k] /= A[k*n+k]
    mov  %rbx, %rax
    imul %r15, %rax
    add  %rbx, %rax                  # k*n + k
    movsd (%r13,%rax,8), %xmm1       # pivot
    lea  1(%rbx), %rcx
div_loop:
    cmp  %r15, %rcx
    jge  skip2
    mov  %rcx, %rax
    imul %r15, %rax
    add  %rbx, %rax                  # i*n + k
    movsd (%r13,%rax,8), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r13,%rax,8)
    inc  %rcx
    jmp  div_loop

skip2:
    # rank-1 update: A[i*n+j] -= A[i*n+k] * A[k*n+j], i,j from k+1
    lea  1(%rbx), %rcx
outer_upd:
    cmp  %r15, %rcx
    jge  next_k
    mov  %rcx, %rax
    imul %r15, %rax
    add  %rbx, %rax                  # i*n + k
    movsd (%r13,%rax,8), %xmm1       # A[i*n+k]
    unpcklpd %xmm1, %xmm1            # broadcast to both lanes
    lea  (%r13,%rax,8), %r8
    add  $8, %r8                     # &A[i*n + k+1]
    mov  %rbx, %rax
    imul %r15, %rax
    add  %rbx, %rax                  # k*n + k
    lea  (%r13,%rax,8), %r9
    add  $8, %r9                     # &A[k*n + k+1]
    mov  %r15, %rax
    sub  %rbx, %rax
    sub  $1, %rax                    # count = n - k - 1 (always >= 0)
    test %rax, %rax
    jz   inner_done
    mov  %rax, %r10                  # remaining
    cmp  $4, %r10
    jl   rem_loop
vec_loop:                            # 4 doubles at a time (bit-identical to scalar)
    movupd (%r8), %xmm0              # A[i*n+j .. j+3]
    movupd (%r9), %xmm2              # A[k*n+j .. j+3]
    mulpd %xmm1, %xmm2
    subpd %xmm2, %xmm0
    movupd %xmm0, (%r8)
    add  $32, %r8
    add  $32, %r9
    sub  $4, %r10
    cmp  $4, %r10
    jge  vec_loop
rem_loop:
    test %r10, %r10
    jz   inner_done
    movsd (%r8), %xmm0
    movsd (%r9), %xmm2
    mulsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, (%r8)
    add  $8, %r8
    add  $8, %r9
    dec  %r10
    jmp  rem_loop
inner_done:
    inc  %rcx
    jmp  outer_upd
next_k:
    inc  %rbx
    cmp  %r15, %rbx
    jl   kloop

    mov  %rbp, %rax                  # return info
    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .section .rodata
    .align 16
absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
