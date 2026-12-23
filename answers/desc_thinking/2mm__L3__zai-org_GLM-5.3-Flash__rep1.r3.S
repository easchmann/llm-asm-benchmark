# mm2 - computes D = beta*D + (alpha*(A*B))*C, using tmp = alpha*(A*B).
#
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# GNU assembler, AT&T syntax, x86-64 System V.
#
# Argument mapping:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack (on entry): 8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D
#
# Strategy (plain scalar SSE2, no long-lived pointer walkers):
#   Phase 1: tmp(i,j) = alpha * sum_k A(i,k)*B(k,j)
#   Phase 2: D(i,l)   = beta*D(i,l) + sum_j tmp(i,j)*C(j,l)
#   Pointers into rows/columns are recomputed from the loop indices,
#   so no walker can drift out of position.

    .text
    .globl mm2
    .type  mm2, @function
mm2:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $32, %rsp

    # Stack frame (rsp moved 48+32 = 80 bytes from entry):
    #    0(%rsp) = ni
    #    8(%rsp) = nk
    #   16(%rsp) = nl
    #   88(%rsp) = B
    #   96(%rsp) = C
    #  104(%rsp) = D
    mov    %rdi, 0(%rsp)          # save ni
    mov    %rdx, 8(%rsp)          # save nk
    mov    %rcx, 16(%rsp)         # save nl

    mov    88(%rsp), %r13         # r13 = B
    mov    96(%rsp), %r14         # r14 = C
    mov    104(%rsp), %rbx        # rbx = D
    mov    %r8,  %rbp             # rbp = tmp
    mov    %r9,  %r12             # r12 = A
    mov    %rsi, %r15             # r15 = nj
    # xmm0 = alpha, xmm1 = beta (kept in registers; only xmm2/xmm3 used below)

# ------------------------------------------------------------------
# Phase 1: for every (i, j): tmp(i,j) = alpha * sum_k A(i,k)*B(k,j)
# ------------------------------------------------------------------
    mov    0(%rsp), %r11          # r11 = rows of A remaining (i)
.Lp1i:
    test   %r11, %r11
    je     .Lp1done
    mov    0(%rsp), %rax
    sub    %r11, %rax             # rax = i  (current row index)

    # r9 = &tmp[i]  (start of tmp row i)
    mov    %rax, %rdx
    imul   %r15, %rdx             # i * nj
    shl    $3, %rdx
    lea    (%rbp,%rdx), %r9

    # r8 = &A[i]   (start of A row i)
    mov    8(%rsp), %rdx
    imul   %rax, %rdx             # nk * i
    shl    $3, %rdx
    lea    (%r12,%rdx), %r8

    mov    %r13, %r10             # r10 = column-j walker in B (starts at j=0)
    mov    %r15, %rdi             # j counter
.Lp1j:
    pxor   %xmm2, %xmm2           # s = 0
    mov    8(%rsp), %rcx          # k = nk
    mov    %r8,  %rdx             # A row i walker (element k)
    mov    %r10, %rsi             # B column j walker (row k)
.Lp1k:
    movsd  (%rdx), %xmm3          # A(i,k)
    mulsd  (%rsi), %xmm3          # * B(k,j)
    addsd  %xmm3, %xmm2           # s += ...
    add    $8, %rdx               # next element in A row
    lea    (%rsi,%r15,8), %rsi    # next B row (stride nj doubles)
    dec    %rcx
    jne    .Lp1k
    mulsd  %xmm0, %xmm2           # s *= alpha
    movsd  %xmm2, (%r9)           # tmp(i,j) = s
    add    $8, %r9                # next tmp element in row
    add    $8, %r10               # next B column
    dec    %rdi
    jne    .Lp1j
    dec    %r11
    jmp    .Lp1i
.Lp1done:

# ------------------------------------------------------------------
# Phase 2: for every (i, l):
#   D(i,l) = beta*D(i,l) + sum_j tmp(i,j)*C(j,l)
# ------------------------------------------------------------------
    mov    0(%rsp), %r11          # r11 = rows of D remaining (i)
.Lp2i:
    test   %r11, %r11
    je     .Lp2done
    mov    0(%rsp), %rax
    sub    %r11, %rax             # rax = i

    # r9 = &tmp[i]  (start of tmp row i)
    mov    %rax, %rdx
    imul   %r15, %rdx             # i * nj
    shl    $3, %rdx
    lea    (%rbp,%rdx), %r9

    # r8 = &D[i]   (start of D row i, also the element walker)
    mov    16(%rsp), %rdx
    imul   %rax, %rdx             # nl * i
    shl    $3, %rdx
    lea    (%rbx,%rdx), %r8

    mov    16(%rsp), %rdi         # l counter
    mov    %r14, %r10             # r10 = column-l walker in C (starts at l=0)
.Lp2l:
    movsd  (%r8), %xmm2           # D(i,l)
    mulsd  %xmm1, %xmm2           # * beta
    mov    %r15, %rcx             # j = nj
    mov    %r9,  %rdx             # tmp row i walker (element j)
    mov    %r10, %rsi             # C column l walker (row j)
.Lp2j:
    movsd  (%rdx), %xmm3          # tmp(i,j)
    mulsd  (%rsi), %xmm3          # * C(j,l)
    addsd  %xmm3, %xmm2           # accumulate
    add    $8, %rdx               # next tmp element in row
    mov    16(%rsp), %rax
    shl    $3, %rax
    add    %rax, %rsi             # next C row (stride nl doubles)
    dec    %rcx
    jne    .Lp2j
    movsd  %xmm2, (%r8)           # store D(i,l)
    add    $8, %r8                # next D element in row
    add    $8, %r10               # next C column
    dec    %rdi
    jne    .Lp2l
    dec    %r11
    jmp    .Lp2i
.Lp2done:

    add    $32, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size  mm2, .-mm2
