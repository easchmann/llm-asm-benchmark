# sort8: sort each group of 8 consecutive longs in place
# void sort8(long n, long *a);
#   %rdi = n, %rsi = a (System V)
        .text
        .globl  sort8
        .type   sort8, @function
sort8:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        pushq   %rsi            # save a
        pushq   %rdi            # save n

        xorl    %ecx, %ecx      # ecx = group offset in elements

.outer:
        cmpq    %rdi, %rcx
        jge     .alldone

        leaq    (%rsi,%rcx,8), %r10   # r10 = &a[group]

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

        # ---- sorting network (Bose-Nelson) ----

        # Step 1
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

        # Step 2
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

        # Step 3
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

        # Step 4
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
        .size   sort8, .-sort8
