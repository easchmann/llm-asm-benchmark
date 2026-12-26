# mm3: G = (A*B)*(C*D) using E and F as scratch
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)

        .text

# Frame offsets (local copies of arguments)
        .equ L_NI, 0
        .equ L_NJ, 8
        .equ L_NK, 16
        .equ L_NL, 24
        .equ L_NM, 32
        .equ L_E,  40
        .equ L_A,  48
        .equ L_B,  56
        .equ L_F,  64
        .equ L_C,  72
        .equ L_D,  80
        .equ L_G,  88
        .equ FRAME, 96

# MATMUL M, N, K, X, Y, Cc
#   Cc[M x N] = X[M x K] * Y[K x N]   (row-major, double precision)
#   Arguments are memory operands holding the values/pointers.
#   Uses rax, rcx, rdx, xmm0, xmm1 as scratch and rbx, rbp, r12-r15
#   (callee-saved; the caller must have saved them).
        .macro MATMUL M, N, K, X, Y, Cc
        mov     \M, %rbx            # i counter (rows left)
        mov     \N, %r15            # row stride of Y = N*8 bytes
        shl     $3, %r15
        mov     \X, %r12            # r12 = start of current row of X
        mov     \Y, %r13            # r13 = start of current column of Y
        mov     \Cc, %r14           # r14 = output pointer (sequential)
1:                                  # ---- i loop ----
        test    %rbx, %rbx
        jz      9f
        mov     \N, %rbp            # j counter (columns left)
2:                                  # ---- j loop ----
        test    %rbp, %rbp
        jz      3f
        mov     \K, %rax            # k counter
        mov     %r12, %rcx          # X walks along the row
        mov     %r13, %rdx          # Y walks down the column
        xorpd   %xmm0, %xmm0
4:                                  # ---- k loop ----
        movsd   (%rcx), %xmm1
        mulsd   (%rdx), %xmm1
        addsd   %xmm1, %xmm0
        add     $8, %rcx
        add     %r15, %rdx
        dec     %rax
        jnz     4b
        movsd   %xmm0, (%r14)
        add     $8, %r14
        add     $8, %r13            # next column of Y
        dec     %rbp
        jmp     2b
3:                                  # ---- end of row ----
        mov     \K, %rax
        shl     $3, %rax
        add     %rax, %r12          # advance X to next row (K*8 bytes)
        mov     \Y, %r13            # reset Y column base
        dec     %rbx
        jmp     1b
9:
        .endm

        .globl  mm3
        .type   mm3, @function
mm3:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $FRAME, %rsp

        # Save register arguments
        mov     %rdi, L_NI(%rsp)
        mov     %rsi, L_NJ(%rsp)
        mov     %rdx, L_NK(%rsp)
        mov     %rcx, L_NL(%rsp)
        mov     %r8,  L_NM(%rsp)
        mov     %r9,  L_E(%rsp)

        # Stack arguments: 8 bytes return addr + 48 bytes pushes + 96 frame
        mov     152(%rsp), %rax     # A
        mov     %rax, L_A(%rsp)
        mov     160(%rsp), %rax     # B
        mov     %rax, L_B(%rsp)
        mov     168(%rsp), %rax     # F
        mov     %rax, L_F(%rsp)
        mov     176(%rsp), %rax     # C
        mov     %rax, L_C(%rsp)
        mov     184(%rsp), %rax     # D
        mov     %rax, L_D(%rsp)
        mov     192(%rsp), %rax     # G
        mov     %rax, L_G(%rsp)

        # Stage 1: E (ni x nj) = A (ni x nk) * B (nk x nj)
        MATMUL  L_NI(%rsp), L_NJ(%rsp), L_NK(%rsp), L_A(%rsp), L_B(%rsp), L_E(%rsp)

        # Stage 2: F (nj x nl) = C (nj x nm) * D (nm x nl)
        MATMUL  L_NJ(%rsp), L_NL(%rsp), L_NM(%rsp), L_C(%rsp), L_D(%rsp), L_F(%rsp)

        # Stage 3: G (ni x nl) = E (ni x nj) * F (nj x nl)
        MATMUL  L_NI(%rsp), L_NL(%rsp), L_NJ(%rsp), L_E(%rsp), L_F(%rsp), L_G(%rsp)

        add     $FRAME, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
