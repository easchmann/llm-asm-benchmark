# mm3:  G = (A*B) * (C*D)
#
#   E = A*B   (ni x nj) -- scratch
#   F = C*D   (nj x nl) -- scratch
#   G = E*F   (ni x nl) -- result
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# System V AMD64:
#   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
#   stack:  A at 16(%rbp), B at 24(%rbp), F at 32(%rbp),
#           C at 40(%rbp), D at 48(%rbp), G at 56(%rbp)

        .text

# ---------------------------------------------------------------------------
# MMUL -- dense double-precision matrix multiply, row-major.
#   inputs:
#     rdi = p   rows of product
#     rsi = q   inner dimension
#     rdx = r   columns of product
#     rcx = X   (p x q)
#     r8  = Y   (q x r)
#     r9  = M   (p x r), receives X*Y   (M does not alias X or Y)
#
#   M[i][j] = sum_k X[i][k] * Y[k][j]
#
#   The inner j-loop is done 4 doubles at a time with AVX (ymm),
#   with a scalar tail for r % 4 elements.
#
#   clobbers: rax, rbx, r10, r11, r12, r13, r14, ymm0-ymm3
# ---------------------------------------------------------------------------
        .macro  MMUL
        xor     %ebx, %ebx              # i = 0
        mov     %r9,  %r12              # &M[i][0]
        mov     %rcx, %r14              # running &X[i][k]
        vxorpd  %ymm0, %ymm0, %ymm0     # zero
.Li\@:
        cmp     %rdi, %rbx
        jge     .Ldone\@

        # ---- zero product row M[i][0..r) ----
        xor     %r10d, %r10d            # j = 0
.Lzv\@:
        lea     4(%r10), %rax
        cmp     %rdx, %rax              # j+4 > r ?
        jg      .Lzs\@
        vmovupd %ymm0, (%r12,%r10,8)
        add     $4, %r10
        jmp     .Lzv\@
.Lzs\@:
        cmp     %rdx, %r10              # j >= r ?
        jge     .Lzd\@
        vmovsd  %xmm0, (%r12,%r10,8)
        inc     %r10
        jmp     .Lzs\@
.Lzd\@:

        # ---- accumulate over k ----
        xor     %r11d, %r11d            # k = 0
        mov     %r8, %r13               # &Y[k][0]
.Lk\@:
        cmp     %rsi, %r11
        jge     .Lkd\@

        vbroadcastsd (%r14), %ymm1      # x = X[i][k]
        add     $8, %r14

        # M[i][j] += x * Y[k][j], 4-wide then scalar tail
        xor     %r10d, %r10d            # j = 0
.Ljv\@:
        lea     4(%r10), %rax
        cmp     %rdx, %rax              # j+4 > r ?
        jg      .Ljs\@
        vmovupd (%r12,%r10,8), %ymm2
        vmovupd (%r13,%r10,8), %ymm3
        vmulpd  %ymm3, %ymm1, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%r12,%r10,8)
        add     $4, %r10
        jmp     .Ljv\@
.Ljs\@:
        cmp     %rdx, %r10              # j >= r ?
        jge     .Ljd\@
        vmovsd  (%r12,%r10,8), %xmm2
        vmovsd  (%r13,%r10,8), %xmm3
        vmulsd  %xmm3, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r12,%r10,8)
        inc     %r10
        jmp     .Ljs\@
.Ljd\@:
        inc     %r11
        lea     (%r13,%rdx,8), %r13     # &Y[k+1][0]
        jmp     .Lk\@
.Lkd\@:
        inc     %rbx
        lea     (%r12,%rdx,8), %r12     # &M[i+1][0]
        jmp     .Li\@
.Ldone\@:
        .endm

# ---------------------------------------------------------------------------
        .globl  mm3
        .type   mm3, @function
mm3:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        sub     $48, %rsp               # six local slots: -40 .. -80(%rbp)

        mov     %rdi, -40(%rbp)         # ni
        mov     %rsi, -48(%rbp)         # nj
        mov     %rdx, -56(%rbp)         # nk
        mov     %rcx, -64(%rbp)         # nl
        mov     %r8,  -72(%rbp)         # nm
        mov     %r9,  -80(%rbp)         # E

        # ---- E = A * B : (ni x nk) * (nk x nj) ----
        mov     -40(%rbp), %rdi         # p = ni
        mov     -56(%rbp), %rsi         # q = nk
        mov     -48(%rbp), %rdx         # r = nj
        mov     16(%rbp),  %rcx         # X = A
        mov     24(%rbp),  %r8          # Y = B
        mov     -80(%rbp), %r9          # M = E
        MMUL

        # ---- F = C * D : (nj x nm) * (nm x nl) ----
        mov     -48(%rbp), %rdi         # p = nj
        mov     -72(%rbp), %rsi         # q = nm
        mov     -64(%rbp), %rdx         # r = nl
        mov     40(%rbp),  %rcx         # X = C
        mov     48(%rbp),  %r8          # Y = D
        mov     32(%rbp),  %r9          # M = F
        MMUL

        # ---- G = E * F : (ni x nj) * (nj x nl) ----
        mov     -40(%rbp), %rdi         # p = ni
        mov     -48(%rbp), %rsi         # q = nj
        mov     -64(%rbp), %rdx         # r = nl
        mov     -80(%rbp), %rcx         # X = E
        mov     32(%rbp),  %r8          # Y = F
        mov     56(%rbp),  %r9          # M = G
        MMUL

        vzeroupper
        add     $48, %rsp
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
