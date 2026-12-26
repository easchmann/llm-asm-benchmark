# mm3: G = (A*B)*(C*D)
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G);
#
# Phase 1: E (ni x nj) = A (ni x nk) * B (nk x nj)
# Phase 2: F (nj x nl) = C (nj x nm) * D (nm x nl)
# Phase 3: G (ni x nl) = E (ni x nj) * F (nj x nl)
#
# Generic kernel (MATMUL), all matrices row-major:
#   Z[r][c] = sum_t X[r][t] * Y[t][c]
#   with r < NR (r8), t < NK (r9), c < NC (r10)
#   X base = r11, Y base = r12, Z base = r13
#
# Clobbers: rax, rdi, rsi, r8-r15, rbx, rbp, xmm0, xmm1 (after saving).

        .text
        .globl  mm3
        .type   mm3, @function

# Stack arguments (offsets relative to rsp inside the frame below)
#   after 6 pushes + sub $48, the 7th..12th arguments are at:
        .set    A_OFF, 104
        .set    B_OFF, 112
        .set    F_OFF, 120
        .set    C_OFF, 128
        .set    D_OFF, 136
        .set    G_OFF, 144

# Local frame slots (rsp-relative)
#   0: ni   8: nj   16: nk   24: nl   32: nm   40: E

        .macro MATMUL
        xor     %r14, %r14                  # r = 0
1:
        cmp     %r8, %r14                   # r < NR ?
        jge     9f

        # rbp = Z + r*NC  (current output row)
        mov     %r14, %rax
        imul    %r10, %rax
        lea     (%r13,%rax,8), %rbp

        # zero output row
        xor     %rbx, %rbx
        xorpd   %xmm1, %xmm1
2:
        cmp     %r10, %rbx
        jge     3f
        movsd   %xmm1, (%rbp,%rbx,8)
        inc     %rbx
        jmp     2b
3:
        # rdi = X + r*NK  (current input row of X)
        mov     %r14, %rax
        imul    %r9, %rax
        lea     (%r11,%rax,8), %rdi

        xor     %r15, %r15                  # t = 0
4:
        cmp     %r9, %r15                   # t < NK ?
        jge     7f

        movsd   (%rdi,%r15,8), %xmm0        # a = X[r][t]

        # rsi = Y + t*NC  (row t of Y)
        mov     %r15, %rax
        imul    %r10, %rax
        lea     (%r12,%rax,8), %rsi

        xor     %rbx, %rbx                  # c = 0
5:
        cmp     %r10, %rbx
        jge     6f
        movsd   (%rsi,%rbx,8), %xmm1        # Y[t][c]
        mulsd   %xmm0, %xmm1                # a * Y[t][c]
        addsd   (%rbp,%rbx,8), %xmm1        # + Z[r][c]
        movsd   %xmm1, (%rbp,%rbx,8)        # store Z[r][c]
        inc     %rbx
        jmp     5b
6:
        inc     %r15
        jmp     4b
7:
        inc     %r14
        jmp     1b
9:
        .endm

mm3:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $48, %rsp

        # Save scalar dimensions and E to local frame
        mov     %rdi, 0(%rsp)               # ni
        mov     %rsi, 8(%rsp)               # nj
        mov     %rdx, 16(%rsp)              # nk
        mov     %rcx, 24(%rsp)              # nl
        mov     %r8,  32(%rsp)              # nm
        mov     %r9,  40(%rsp)              # E

        # ---- Phase 1: E = A * B ----
        # rows = ni, inner = nk, cols = nj
        mov     0(%rsp), %r8
        mov     16(%rsp), %r9
        mov     8(%rsp), %r10
        mov     A_OFF(%rsp), %r11
        mov     B_OFF(%rsp), %r12
        mov     40(%rsp), %r13
        MATMUL

        # ---- Phase 2: F = C * D ----
        # rows = nj, inner = nm, cols = nl
        mov     8(%rsp), %r8
        mov     32(%rsp), %r9
        mov     24(%rsp), %r10
        mov     C_OFF(%rsp), %r11
        mov     D_OFF(%rsp), %r12
        mov     F_OFF(%rsp), %r13
        MATMUL

        # ---- Phase 3: G = E * F ----
        # rows = ni, inner = nj, cols = nl
        mov     0(%rsp), %r8
        mov     8(%rsp), %r9
        mov     24(%rsp), %r10
        mov     40(%rsp), %r11
        mov     F_OFF(%rsp), %r12
        mov     G_OFF(%rsp), %r13
        MATMUL

        add     $48, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
