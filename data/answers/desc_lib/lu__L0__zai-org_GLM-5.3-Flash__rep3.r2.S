# long lu(long n, double *A, long *ipiv)
# LU factorization with partial pivoting, row-major A.
# Matches C semantics exactly (IEEE double ops, no FMA).
# Registers:
#   r15 = n, r13 = A, r14 = ipiv, rbx = k, rbp = info, r12 = p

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
    movapd absmask(%rip), %xmm4      # |x| mask (xmm4 preserved throughout)

kloop:
    # ---- pivot search: p = argmax_{i>=k} |A[i*n+k]| ----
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

    # ---- check pivot A[p*n+k] != 0.0 ----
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
    # ---- swap rows k and p if p != k ----
    cmp  %rbx, %r12
    je   after_swap
    xor  %ecx, %ecx                  # j = 0
swap_loop:
    cmp  %r15, %rcx
    jge  after_swap
    mov  %rbx, %rax
    imul %r15, %rax
    add  %rcx, %rax                  # k*n + j
    mov  %r12, %rdx
    imul %r15, %rdx
    add  %rcx, %rdx                  # p*n + j
    movsd (%r13,%rax,8), %xmm0       # t
    movsd (%r13,%rdx,8), %xmm1
    movsd %xmm1, (%r13,%rax,8)
    movsd %xmm0, (%r13,%rdx,8)
    inc  %rcx
    jmp  swap_loop
after_swap:
    # ---- for i = k+1..n-1: A[i*n+k] /= A[k*n+k] ----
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
    # ---- rank-1 update: A[i][j] -= A[i][k] * A[k][j], i,j from k+1 ----
    lea  1(%rbx), %rcx               # i = k + 1
outer_upd:
    cmp  %r15, %rcx
    jge  next_k
    mov  %rcx, %rax
    imul %r15, %rax
    add  %rbx, %rax                  # i*n + k
    movsd (%r13,%rax,8), %xmm1       # A[i][k]
    unpcklpd %xmm1, %xmm1            # broadcast to both xmm lanes
    lea  (%r13,%rax,8), %r8
    add  $8, %r8                     # &A[i][k+1]
    mov  %rbx, %rdx
    imul %r15, %rdx
    add  %rbx, %rdx                  # k*n + k
    lea  (%r13,%rdx,8), %r9
    add  $8, %r9                     # &A[k][k+1]
    mov  %r15, %rdx
    sub  %rbx, %rdx
    sub  $1, %rdx                    # count = n - k - 1
    test %rdx, %rdx
    jz   inner_done

vec4:                                # 4 doubles at a time (2 x xmm, exactly
    cmp  $4, %rdx                    #   the same scalar mul/sub ops)
    jl   rem2
    movupd (%r8), %xmm0              # A[i][j .. j+1]
    movupd 16(%r8), %xmm2            # A[i][j+2 .. j+3]
    movupd (%r9), %xmm3              # A[k][j .. j+1]
    mulpd %xmm1, %xmm3
    subpd %xmm3, %xmm0
    movupd %xmm0, (%r8)
    movupd 16(%r9), %xmm3            # A[k][j+2 .. j+3]
    mulpd %xmm1, %xmm3
    subpd %xmm3, %xmm2
    movupd %xmm2, 16(%r8)
    add  $32, %r8
    add  $32, %r9
    sub  $4, %rdx
    jmp  vec4
rem2:                                # 2 doubles
    cmp  $2, %rdx
    jl   rem1
    movupd (%r8), %xmm0
    movupd (%r9), %xmm3
    mulpd %xmm1, %xmm3
    subpd %xmm3, %xmm0
    movupd %xmm0, (%r8)
    add  $16, %r8
    add  $16, %r9
    sub  $2, %rdx
rem1:                                # 1 double
    test %rdx, %rdx
    jz   inner_done
    movsd (%r8), %xmm0
    movsd (%r9), %xmm3
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm0
    movsd %xmm0, (%r8)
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

    # .size must be evaluated while still in .text (same section as lu),
    # otherwise the cross-section difference is not a constant.
    .size lu, .-lu

    .section .rodata
    .align 16
absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
