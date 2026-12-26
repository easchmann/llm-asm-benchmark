# mm2 - D = beta*D + (alpha*(A*B))*C, with tmp holding alpha*(A*B)
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# GNU assembler, AT&T syntax, System V x86-64.
# Uses AVX/AVX2 (256-bit doubles) with scalar tails; no AVX-512, no calls.
#
# Register assignment at entry:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   Stack args (System V): B at 8(%rsp), C at 16(%rsp), D at 24(%rsp)
#   on entry; after 6 pushes (48) + sub $16, they are at
#   72(%rsp), 80(%rsp), 88(%rsp).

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
    sub    $16, %rsp

    # stack slots: 0(%rsp) = ni, 8(%rsp) = nk
    mov    %rdi, (%rsp)
    mov    %rdx, 8(%rsp)

    mov    72(%rsp), %r15          # r15 = B
    mov    80(%rsp), %r14          # r14 = C
    mov    88(%rsp), %r13          # r13 = D

    mov    %rsi, %rbp              # rbp = nj
    mov    %rcx, %rbx              # rbx = nl

    vbroadcastsd %xmm0, %ymm0      # ymm0 = alpha (all lanes)
    vbroadcastsd %xmm1, %ymm1      # ymm1 = beta  (all lanes)

    mov    %r8,  %r12              # r12 = tmp base
    mov    %r8,  %r10              # r10 = current tmp row (walker)
    # r9  = A (current A element walker, runs off the end of each row
    #        exactly into the start of the next row)
    # rdi = remaining rows i (counter)

# ------------------------------------------------------------------
# Phase 1: tmp(i,j) = alpha * sum_k A(i,k)*B(k,j)
#   For each row i: zero the tmp row, then for each k accumulate
#   (alpha*A(i,k)) * Brow_k into the tmp row (gaxpy form).
# ------------------------------------------------------------------
.Lp1row:
    test   %rdi, %rdi
    je     .Lp1done

    # zero tmp row (nj doubles at r10)
    vxorpd %xmm3, %xmm3, %xmm3
    mov    %rbp, %rcx
    mov    %r10, %rsi
.Lz:
    cmp    $4, %rcx
    jb     .Lzt
    vmovupd %ymm3, (%rsi)
    add    $32, %rsi
    sub    $4, %rcx
    jmp    .Lz
.Lzt:
    test   %rcx, %rcx
    je     .Lzdone
    vmovsd %xmm3, (%rsi)
    add    $8, %rsi
    dec    %rcx
    jmp    .Lzt
.Lzdone:
    # k loop: r11 = k counter, rdx = B row k walker,
    #         r9 walks A(i,0), A(i,1), ...
    mov    8(%rsp), %r11           # k = nk
    mov    %r15, %rdx              # B row 0
.Lk:
    # scalar = alpha * A(i,k), broadcast
    vmulsd (%r9), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # tmp row (r10) += bcast * Brow_k (rdx), nj doubles (rbp)
    mov    %rbp, %rcx
    mov    %r10, %rsi
.Lkc:
    cmp    $4, %rcx
    jb     .Lkct
    vmulpd (%rdx), %ymm2, %ymm3
    vaddpd (%rsi), %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)
    add    $32, %rdx
    add    $32, %rsi
    sub    $4, %rcx
    jmp    .Lkc
.Lkct:
    test   %rcx, %rcx
    je     .Lkcd
    vmulsd (%rdx), %xmm2, %xmm3
    vaddsd (%rsi), %xmm3, %xmm3
    vmovsd %xmm3, (%rsi)
    add    $8, %rdx
    add    $8, %rsi
    dec    %rcx
    jmp    .Lkct
.Lkcd:
    add    $8, %r9                 # next A element
    dec    %r11
    jne    .Lk

    # r9 has now advanced by nk*8 within this row, i.e. it points
    # exactly at the start of the next A row - no extra adjustment.
    # Advance tmp row by nj*8.
    mov    %rbp, %rax
    shl    $3, %rax
    add    %rax, %r10
    dec    %rdi
    jmp    .Lp1row
.Lp1done:

# ------------------------------------------------------------------
# Phase 2: D(i,l) = beta*D(i,l) + sum_j tmp(i,j)*C(j,l)
#   For each row i: scale the D row by beta, then for each j
#   accumulate tmp(i,j) * Crow_j into the D row.
# ------------------------------------------------------------------
    mov    (%rsp), %rdi            # i = ni
    mov    %r13, %r8               # r8  = current D row walker
    mov    %r12, %r11              # r11 = current tmp element walker
.Lp2row:
    test   %rdi, %rdi
    je     .Ldone

    # D row *= beta (nl doubles at r8)
    mov    %rbx, %rcx
    mov    %r8, %rsi
.Lb:
    cmp    $4, %rcx
    jb     .Lbt
    vmulpd (%rsi), %ymm1, %ymm3
    vmovupd %ymm3, (%rsi)
    add    $32, %rsi
    sub    $4, %rcx
    jmp    .Lb
.Lbt:
    test    %rcx, %rcx
    je     .Lbd
    vmulsd (%rsi), %xmm1, %xmm3
    vmovsd %xmm3, (%rsi)
    add    $8, %rsi
    dec    %rcx
    jmp    .Lbt
.Lbd:
    # j loop: rcx = j counter, rdx = C row j walker, r11 = &tmp(i,j)
    mov    %rbp, %rcx
    mov    %r14, %rdx              # C row 0
.Lj2:
    vbroadcastsd (%r11), %ymm2     # ymm2/xmm2 low = tmp(i,j)
    mov    %rbx, %rax              # column counter = nl
    mov    %r8, %rsi               # D row copy
.Lc2:
    cmp    $4, %rax
    jb     .Lct2
    vmulpd (%rdx), %ymm2, %ymm3
    vaddpd (%rsi), %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)
    add    $32, %rdx
    add    $32, %rsi
    sub    $4, %rax
    jmp    .Lc2
.Lct2:
    test   %rax, %rax
    je     .Lcd2
    vmulsd (%rdx), %xmm2, %xmm3
    vaddsd (%rsi), %xmm3, %xmm3
    vmovsd %xmm3, (%rsi)
    add    $8, %rdx
    add    $8, %rsi
    dec    %rax
    jmp    .Lct2
.Lcd2:
    add    $8, %r11                # next tmp element
    mov    %rbx, %rax
    shl    $3, %rax
    add    %rax, %rdx              # advance C row by nl*8
    dec    %rcx
    jne    .Lj2

    # r11 has now advanced by nj*8 within this tmp row, i.e. it points
    # exactly at the start of the next tmp row - no extra adjustment.
    # Advance D row by nl*8.
    mov    %rbx, %rax
    shl    $3, %rax
    add    %rax, %r8
    dec    %rdi
    jmp    .Lp2row
.Ldone:
    vzeroupper
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size  mm2, .-mm2
