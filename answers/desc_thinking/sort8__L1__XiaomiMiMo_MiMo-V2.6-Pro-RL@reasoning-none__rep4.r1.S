        .text
        .globl  sort8
sort8:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rsi
        pushq   %rdi

        movq    %rdx, %rdi        # rdi = a
        movq    %rcx, %rsi        # rsi = n

        xorl    %ecx, %ecx        # ecx = group offset (in elements)

.outer:
        cmpq    %rsi, %rcx
        jge     .alldone

        leaq    (%rdi,%rcx,8), %r10   # r10 = &a[group]

        movq    (%r10), %r12          # e0
        movq    8(%r10), %r13         # e1
        movq    16(%r10), %r14        # e2
        movq    24(%r10), %r15        # e3
        movq    32(%r10), %rdx        # e4
        movq    40(%r10), %rbx        # e5
        pushq   %rdi
        pushq   %rsi
        movq    48(%r10), %rdi        # e6
        movq    56(%r10), %rsi        # e7

        # ---- Bose-Nelson sorting network for 8 inputs ----
        cmpq    %r13, %r12
        cmovle  %r12, %rax
        # instead: use compare + conditional move pair
        # (rewritten compactly)
        # cmp r12,r13; cmova r13,r12 ; cmova r12 -> but need two regs.
        # We use the explicit pattern:
        #   if (r12 > r13) swap(r12,r13)
        # implemented as:
        #   mov r12 -> rax ; cmovg r13 -> r12 ; cmovg rax -> r13
        # But flags must come from cmp r12,r13. Let's redo each properly.

        # Actually we can simply do:
        #   cmp r12, r13 ; jle .s0 ; xchg r12, r13
        # but xchg reg,reg is slow; use cmov.

        # I'll rewrite cleanly below (overwriting the bogus cmovle above).

        # Step 1: (0,3) (1,7) (2,6) (4,5)
        movq    %r12, %rax
        cmpq    %r15, %r12
        cmovg   %r15, %r12
        cmovg   %rax, %r15

        movq    %r13, %rax
        cmpq    %rsi, %r13
        cmovg   %rsi, %r13
        cmovg   %rax, %rsi

        movq    %r14, %rax
        cmpq    %rdi, %r14
        cmovg   %rdi, %r14
        cmovg   %rax, %rdi

        movq    %rdx, %rax
        cmpq    %rbx, %rdx
        cmovg   %rbx, %rdx
        cmovg   %rax, %rbx

        # Step 2: (2,4) (3,5) (0,2) (1,4) (6,7) (3,4) (5,6) (1,2) (4,5)
        movq    %r14, %rax
        cmpq    %rdx, %r14
        cmovg   %rdx, %r14
        cmovg   %rax, %rdx

        movq    %r15, %rax
        cmpq    %rbx, %r15
        cmovg   %rbx, %r15
        cmovg   %rax, %rbx

        movq    %r12, %rax
        cmpq    %r14, %r12
        cmovg   %r14, %r12
        cmovg   %rax, %r14

        movq    %r13, %rax
        cmpq    %rdx, %r13
        cmovg   %rdx, %r13
        cmovg   %rax, %rdx

        movq    %rdi, %rax
        cmpq    %rsi, %rdi
        cmovg   %rsi, %rdi
        cmovg   %rax, %rsi

        movq    %r15, %rax
        cmpq    %rdx, %r15
        cmovg   %rdx, %r15
        cmovg   %rax, %rdx

        movq    %rbx, %rax
        cmpq    %rsi, %rbx
        cmovg   %rsi, %rbx
        cmovg   %rax, %rsi

        movq    %r12, %rax
        cmpq    %r13, %r12
        cmovg   %r13, %r12
        cmovg   %rax, %r13

        movq    %r14, %rax
        cmpq    %rdx, %r14
        cmovg   %rdx, %r14
        cmovg   %rax, %rdx

        movq    %rbx, %rax
        cmpq    %rsi, %rbx
        cmovg   %rsi, %rbx
        cmovg   %rax, %rsi

        # Step 3: (0,2) (1,3) (2,3) (4,6) (5,7) (6,7) (2,2)...
        movq    %r12, %rax
        cmpq    %r14, %r12
        cmovg   %r14, %r12
        cmovg   %rax, %r14

        movq    %r13, %rax
        cmpq    %r15, %r13
        cmovg   %r15, %r13
        cmovg   %rax, %r15

        movq    %r14, %rax
        cmpq    %r15, %r14
        cmovg   %r15, %r14
        cmovg   %rax, %r15

        movq    %rdx, %rax
        cmpq    %rdi, %rdx
        cmovg   %rdi, %rdx
        cmovg   %rax, %rdi

        movq    %rbx, %rax
        cmpq    %rsi, %rbx
        cmovg   %rsi, %rbx
        cmovg   %rax, %rsi

        movq    %rdi, %rax
        cmpq    %rsi, %rdi
        cmovg   %rsi, %rdi
        cmovg   %rax, %rsi

        movq    %r14, %rax
        cmpq    %rdx, %r14
        cmovg   %rdx, %r14
        cmovg   %rax, %rdx

        movq    %r15, %rax
        cmpq    %rbx, %r15
        cmovg   %rbx, %r15
        cmovg   %rax, %rbx

        movq    %rdx, %rax
        cmpq    %r15, %rdx
        cmovg   %r15, %rdx
        cmovg   %rax, %r15

        # Step 4: (0,1) (2,3) (4,5) (6,7) final swaps
        movq    %r12, %rax
        cmpq    %r13, %r12
        cmovg   %r13, %r12
        cmovg   %rax, %r13

        movq    %r14, %rax
        cmpq    %r15, %r14
        cmovg   %r15, %r14
        cmovg   %rax, %r15

        movq    %rdx, %rax
        cmpq    %rbx, %rdx
        cmovg   %rbx, %rdx
        cmovg   %rax, %rbx

        movq    %rdi, %rax
        cmpq    %rsi, %rdi
        cmovg   %rsi, %rdi
        cmovg   %rax, %rsi

        # Store
        popq    %rsi
        popq    %rdi

        movq    %r12, (%r10)
        movq    %r13, 8(%r10)
        movq    %r14, 16(%r10)
        movq    %r15, 24(%r10)
        movq    %rdx, 32(%r10)
        movq    %rbx, 40(%r10)
        movq    %rdi, 48(%r10)
        movq    %rsi, 56(%r10)

        addq    $8, %rcx
        jmp     .outer

.alldone:
        popq    %rdi
        popq    %rsi
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
