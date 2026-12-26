        .file "mm3.S"
        .text

        .macro matmul res, a, b, rows, cols, inner
        # Computes res = a * b, where a is rows x inner, b is inner x cols
        # Uses scalar double operations.

        movq $0, %rdi          # i = 0
.LM\@_i_loop:
        cmpq \rows, %rdi
        jge .LM\@_i_end

        # r11 = \res + i * \cols * 8
        movq %rdi, %rax
        imulq \cols, %rax
        leaq (\res,%rax,8), %r11

        # Zero row i of result
        xorps %xmm2, %xmm2
        movq $0, %rcx          # j = 0
.LM\@_zero_loop:
        cmpq \cols, %rcx
        jge .LM\@_zero_end
        movsd %xmm2, (%r11,%rcx,8)
        incq %rcx
        jmp .LM\@_zero_loop
.LM\@_zero_end:

        # k loop
        movq $0, %rsi          # k = 0
.LM\@_k_loop:
        cmpq \inner, %rsi
        jge .LM\@_k_end

        # alpha = a[i][k]
        movq %rdi, %rax
        imulq \inner, %rax
        addq %rsi, %rax
        leaq (\a,%rax,8), %rcx
        movsd (%rcx), %xmm0

        # row pointer for b[k][*]
        movq %rsi, %rax
        imulq \cols, %rax
        leaq (\b,%rax,8), %rdx

        # j loop
        movq $0, %rcx          # j = 0
.LM\@_j_loop:
        cmpq \cols, %rcx
        jge .LM\@_j_end
        movsd (%rdx,%rcx,8), %xmm1
        mulsd %xmm0, %xmm1
        addsd (%r11,%rcx,8), %xmm1
        movsd %xmm1, (%r11,%rcx,8)
        incq %rcx
        jmp .LM\@_j_loop
.LM\@_j_end:

        incq %rsi
        jmp .LM\@_k_loop
.LM\@_k_end:

        incq %rdi
        jmp .LM\@_i_loop
.LM\@_i_end:
        .endm

        .globl mm3
        .type mm3, @function
mm3:
        pushq %rbp
        movq %rsp, %rbp
        pushq %rbx
        pushq %r12
        pushq %r13
        pushq %r14
        pushq %r15
        subq $64, %rsp

        # Save sizes in callee-saved registers
        movq %rdi, %r12    # ni
        movq %rsi, %r13    # nj
        movq %rdx, %r14    # nk
        movq %rcx, %r15    # nl
        movq %r8, %rbx     # nm

        # Save E pointer for later
        movq %r9, -96(%rbp)

        # ---- Compute E = A * B ----
        movq %r9, %r8           # E
        movq 16(%rbp), %r9      # A
        movq 24(%rbp), %r10     # B
        matmul %r8, %r9, %r10, %r12, %r13, %r14

        # ---- Compute F = C * D ----
        movq 32(%rbp), %r8      # F
        movq 40(%rbp), %r9      # C
        movq 48(%rbp), %r10     # D
        matmul %r8, %r9, %r10, %r13, %r15, %rbx
        movq %r8, -104(%rbp)    # save F

        # ---- Compute G = E * F ----
        movq 56(%rbp), %r8      # G
        movq -96(%rbp), %r9     # E
        movq -104(%rbp), %r10   # F
        matmul %r8, %r9, %r10, %r12, %r15, %r13

        addq $64, %rsp
        popq %r15
        popq %r14
        popq %r13
        popq %r12
        popq %rbx
        popq %rbp
        ret
        .size mm3, .-mm3
