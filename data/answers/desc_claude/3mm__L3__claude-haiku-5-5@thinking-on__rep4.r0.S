# mm3: G = (A*B) * (C*D)
#   E[ni x nj] = A[ni x nk] * B[nk x nj]
#   F[nj x nl] = C[nj x nm] * D[nm x nl]
#   G[ni x nl] = E[ni x nj] * F[nj x nl]
#
# System V AMD64 ABI:
#   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
#   stack (at entry): 8=A, 16=B, 24=F, 32=C, 40=D, 48=G

        .text
        .globl  mm3
        .type   mm3, @function

# Frame layout (offsets from %rsp inside the body):
#   0 ni, 8 nj, 16 nk, 24 nl, 32 nm, 40 E
# Stack arguments after 6 pushes + 48-byte frame:
#   entry offset 8 -> 104(%rsp), and each following argument is 8 bytes further.
        .set S_NI, 0
        .set S_NJ, 8
        .set S_NK, 16
        .set S_NL, 24
        .set S_NM, 32
        .set S_E,  40
        .set S_A,  104
        .set S_B,  112
        .set S_F,  120
        .set S_C,  128
        .set S_D,  136
        .set S_G,  144

# MATMUL M, N, K, X, Y, Z
#   Z[M x N] = X[M x K] * Y[K x N]   (row-major, 8-byte doubles)
#   Each argument is a memory operand holding the value (or base pointer).
#   Uses rbx, rbp, r12-r15 (saved in prologue), plus scratch registers.
        .macro MATMUL m, n, k, x, y, z
        mov     \m, %rbx            # rbx = M
        mov     \n, %r12            # r12 = N
        mov     \k, %r13            # r13 = K
        mov     \x, %r14            # r14 = X base
        mov     \y, %r15            # r15 = Y base
        mov     \z, %rbp            # rbp = Z base
        lea     (,%r12,8), %rsi     # rsi = N*8 (row stride of Y and Z)
        lea     (,%r13,8), %rdi     # rdi = K*8 (row stride of X)
        xor     %r8, %r8            # i = 0
1:
        cmp     %rbx, %r8
        jge     9f
        mov     %r8, %rax
        imul    %rsi, %rax
        add     %rbp, %rax          # rax = &Z[i][0]
        mov     %r8, %r11
        imul    %rdi, %r11
        add     %r14, %r11          # r11 = &X[i][0]
        # zero Z[i][*]
        xor     %r9, %r9
2:
        cmp     %r12, %r9
        jge     3f
        movq    $0, (%rax,%r9,8)
        inc     %r9
        jmp     2b
3:
        xor     %r10, %r10          # k = 0
        mov     %r15, %rdx          # rdx = &Y[k][0]
4:
        cmp     %r13, %r10
        jge     8f
        movsd   (%r11,%r10,8), %xmm0    # a = X[i][k]
        xor     %r9, %r9
5:
        cmp     %r12, %r9
        jge     6f
        movsd   (%rdx,%r9,8), %xmm1     # Y[k][j]
        mulsd   %xmm0, %xmm1
        addsd   (%rax,%r9,8), %xmm1     # + Z[i][j]
        movsd   %xmm1, (%rax,%r9,8)
        inc     %r9
        jmp     5b
6:
        add     %rsi, %rdx          # next row of Y
        inc     %r10
        jmp     4b
8:
        inc     %r8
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

        mov     %rdi, S_NI(%rsp)
        mov     %rsi, S_NJ(%rsp)
        mov     %rdx, S_NK(%rsp)
        mov     %rcx, S_NL(%rsp)
        mov     %r8,  S_NM(%rsp)
        mov     %r9,  S_E(%rsp)

        # E = A * B : (ni x nk) * (nk x nj)
        MATMUL  S_NI(%rsp), S_NJ(%rsp), S_NK(%rsp), S_A(%rsp), S_B(%rsp), S_E(%rsp)

        # F = C * D : (nj x nm) * (nm x nl)
        MATMUL  S_NJ(%rsp), S_NL(%rsp), S_NM(%rsp), S_C(%rsp), S_D(%rsp), S_F(%rsp)

        # G = E * F : (ni x nj) * (nj x nl)
        MATMUL  S_NI(%rsp), S_NL(%rsp), S_NJ(%rsp), S_E(%rsp), S_F(%rsp), S_G(%rsp)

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
