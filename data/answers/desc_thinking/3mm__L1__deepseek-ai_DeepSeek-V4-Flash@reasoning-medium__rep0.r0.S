        .text
        .globl mm3
mm3:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $56, %rsp

        # Save dimension and pointer arguments in callee‑saved / stack.
        movq    %rdi, %r12          # ni
        movq    %rsi, %r13          # nj
        movq    %rdx, %r14          # nk
        movq    %rcx, %r15          # nl
        movq    %r8, %rbx           # nm
        movq    %r9, %rbp           # E

        # Load the 7th–12th arguments from the stack into local slots.
        movq    112(%rsp), %rax
        movq    %rax, 0(%rsp)       # A
        movq    120(%rsp), %rax
        movq    %rax, 8(%rsp)       # B
        movq    128(%rsp), %rax
        movq    %rax, 16(%rsp)      # F
        movq    136(%rsp), %rax
        movq    %rax, 24(%rsp)      # C
        movq    144(%rsp), %rax
        movq    %rax, 32(%rsp)      # D
        movq    152(%rsp), %rax
        movq    %rax, 40(%rsp)      # G

        # -------------------------------------------------------------
        # E = A * B   (ni×nk)*(nk×nj) -> ni×nj
        # -------------------------------------------------------------
        movq    0(%rsp), %r8        # A
        movq    8(%rsp), %r9        # B

        movq    $0, %r10            # i = 0
.L_E_i_start:
        cmpq    %r12, %r10
        jge     .L_E_i_end

        movq    $0, %r11            # j = 0
.L_E_j_start:
        cmpq    %r13, %r11
        jge     .L_E_j_end

        xorpd   %xmm0, %xmm0        # sum = 0.0
        movq    $0, %rax            # k = 0
.L_E_k_start:
        cmpq    %r14, %rax
        jge     .L_E_k_end

        # load A[i][k]
        movq    %r10, %rdx
        imulq   %r14, %rdx
        addq    %rax, %rdx
        movsd   (%r8,%rdx,8), %xmm1

        # load B[k][j]
        movq    %rax, %rdx
        imulq   %r13, %rdx
        addq    %r11, %rdx
        movsd   (%r9,%rdx,8), %xmm2

        mulsd   %xmm1, %xmm2
        addsd   %xmm2, %xmm0        # sum += A[i][k]*B[k][j]

        incq    %rax
        jmp     .L_E_k_start
.L_E_k_end:

        # store E[i][j]
        movq    %r10, %rdx
        imulq   %r13, %rdx
        addq    %r11, %rdx
        movsd   %xmm0, (%rbp,%rdx,8)

        incq    %r11
        jmp     .L_E_j_start
.L_E_j_end:
        incq    %r10
        jmp     .L_E_i_start
.L_E_i_end:

        # -------------------------------------------------------------
        # F = C * D   (nj×nm)*(nm×nl) -> nj×nl
        # -------------------------------------------------------------
        movq    24(%rsp), %r8       # C
        movq    32(%rsp), %r9       # D
        movq    16(%rsp), %rdi      # F

        movq    $0, %r10            # i = 0
.L_F_i_start:
        cmpq    %r13, %r10          # nj
        jge     .L_F_i_end

        movq    $0, %r11            # j = 0
.L_F_j_start:
        cmpq    %r15, %r11          # nl
        jge     .L_F_j_end

        xorpd   %xmm0, %xmm0
        movq    $0, %rax            # k = 0
.L_F_k_start:
        cmpq    %rbx, %rax          # nm
        jge     .L_F_k_end

        # load C[i][k]
        movq    %r10, %rdx
        imulq   %rbx, %rdx
        addq    %rax, %rdx
        movsd   (%r8,%rdx,8), %xmm1

        # load D[k][j]
        movq    %rax, %rdx
        imulq   %r15, %rdx
        addq    %r11, %rdx
        movsd   (%r9,%rdx,8), %xmm2

        mulsd   %xmm1, %xmm2
        addsd   %xmm2, %xmm0

        incq    %rax
        jmp     .L_F_k_start
.L_F_k_end:

        # store F[i][j]
        movq    %r10, %rdx
        imulq   %r15, %rdx
        addq    %r11, %rdx
        movsd   %xmm0, (%rdi,%rdx,8)

        incq    %r11
        jmp     .L_F_j_start
.L_F_j_end:
        incq    %r10
        jmp     .L_F_i_start
.L_F_i_end:

        # -------------------------------------------------------------
        # G = E * F   (ni×nj)*(nj×nl) -> ni×nl
        # -------------------------------------------------------------
        movq    16(%rsp), %r9       # F
        movq    40(%rsp), %rdi      # G

        movq    $0, %r10            # i = 0
.L_G_i_start:
        cmpq    %r12, %r10          # ni
        jge     .L_G_i_end

        movq    $0, %r11            # j = 0
.L_G_j_start:
        cmpq    %r15, %r11          # nl
        jge     .L_G_j_end

        xorpd   %xmm0, %xmm0
        movq    $0, %rax            # k = 0
.L_G_k_start:
        cmpq    %r13, %rax          # nj
        jge     .L_G_k_end

        # load E[i][k]
        movq    %r10, %rdx
        imulq   %r13, %rdx
        addq    %rax, %rdx
        movsd   (%rbp,%rdx,8), %xmm1

        # load F[k][j]
        movq    %rax, %rdx
        imulq   %r15, %rdx
        addq    %r11, %rdx
        movsd   (%r9,%rdx,8), %xmm2

        mulsd   %xmm1, %xmm2
        addsd   %xmm2, %xmm0

        incq    %rax
        jmp     .L_G_k_start
.L_G_k_end:

        # store G[i][j]
        movq    %r10, %rdx
        imulq   %r15, %rdx
        addq    %r11, %rdx
        movsd   %xmm0, (%rdi,%rdx,8)

        incq    %r11
        jmp     .L_G_j_start
.L_G_j_end:
        incq    %r10
        jmp     .L_G_i_start
.L_G_i_end:

        # Epilogue
        addq    $56, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
