# sort8: sort each group of 8 consecutive longs in place
# void sort8(long n, long *a);
#   %rdi = n, %rsi = a  (System V AMD64)
        .text
        .globl  sort8
        .type   sort8, @function
sort8:
        testq   %rdi, %rdi
        jle     .done

        # preserve callee-saved registers used below
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        # r8 = end pointer &a[n]
        leaq    (%rsi,%rdi,8), %r8

.Lloop:
        # load the 8 elements
        movq    (%rsi),     %r10      # b0
        movq    8(%rsi),    %r11      # b1
        movq    16(%rsi),   %rdi      # b2
        movq    24(%rsi),   %rcx      # b3
        movq    32(%rsi),   %rdx      # b4
        movq    40(%rsi),   %r9       # b5
        movq    48(%rsi),   %r12      # b6
        movq    56(%rsi),   %rbx      # b7

        # ---------- Bose-Nelson (19 compare-exchange) ----------
        # (i,j): min -> i, max -> j ; temp in %r13

        # (0,1)
        movq    %r10, %r13
        cmpq    %r11, %r10
        cmovg   %r11, %r10
        cmovg   %r13, %r11
        # (2,3)
        movq    %rdi, %r13
        cmpq    %rcx, %rdi
        cmovg   %rcx, %rdi
        cmovg   %r13, %rcx
        # (4,5)
        movq    %rdx, %r13
        cmpq    %r9, %rdx
        cmovg   %r9, %rdx
        cmovg   %r13, %r9
        # (6,7)
        movq    %r12, %r13
        cmpq    %rbx, %r12
        cmovg   %rbx, %r12
        cmovg   %r13, %rbx

        # (0,2)
        movq    %r10, %r13
        cmpq    %rdi, %r10
        cmovg   %rdi, %r10
        cmovg   %r13, %rdi
        # (1,3)
        movq    %r11, %r13
        cmpq    %rcx, %r11
        cmovg   %rcx, %r11
        cmovg   %r13, %rcx
        # (4,6)
        movq    %rdx, %r13
        cmpq    %r12, %rdx
        cmovg   %r12, %rdx
        cmovg   %r13, %r12
        # (5,7)
        movq    %r9, %r13
        cmpq    %rbx, %r9
        cmovg   %rbx, %r9
        cmovg   %r13, %rbx

        # (0,4)
        movq    %r10, %r13
        cmpq    %rdx, %r10
        cmovg   %rdx, %r10
        cmovg   %r13, %rdx
        # (3,7)
        movq    %rcx, %r13
        cmpq    %rbx, %rcx
        cmovg   %rbx, %rcx
        cmovg   %r13, %rbx
        # (2,6)
        movq    %rdi, %r13
        cmpq    %r12, %rdi
        cmovg   %r12, %rdi
        cmovg   %r13, %r12
        # (1,5)
        movq    %r11, %r13
        cmpq    %r9, %r11
        cmovg   %r9, %r11
        cmovg   %r13, %r9

        # (0,2)
        movq    %r10, %r13
        cmpq    %rdi, %r10
        cmovg   %rdi, %r10
        cmovg   %r13, %rdi
        # (4,6)
        movq    %rdx, %r13
        cmpq    %r12, %rdx
        cmovg   %r12, %rdx
        cmovg   %r13, %r12

        # (1,4)
        movq    %r11, %r13
        cmpq    %rdx, %r11
        cmovg   %rdx, %r11
        cmovg   %r13, %rdx
        # (3,5)
        movq    %rcx, %r13
        cmpq    %r9, %rcx
        cmovg   %r9, %rcx
        cmovg   %r13, %r9

        # (2,4)
        movq    %rdi, %r13
        cmpq    %rdx, %rdi
        cmovg   %rdx, %rdi
        cmovg   %r13, %rdx
        # (3,6)
        movq    %rcx, %r13
        cmpq    %r12, %rcx
        cmovg   %r12, %rcx
        cmovg   %r13, %r12

        # (3,4)
        movq    %rcx, %r13
        cmpq    %rdx, %rcx
        cmovg   %rdx, %rcx
        cmovg   %r13, %rdx
        # (5,6)
        movq    %r9, %r13
        cmpq    %r12, %r9
        cmovg   %r12, %r9
        cmovg   %r13, %r12

        # store sorted group
        movq    %r10, (%rsi)
        movq    %r11, 8(%rsi)
        movq    %rdi, 16(%rsi)
        movq    %rcx, 24(%rsi)
        movq    %rdx, 32(%rsi)
        movq    %r9,  40(%rsi)
        movq    %r12, 48(%rsi)
        movq    %rbx, 56(%rsi)

        addq    $64, %rsi
        cmpq    %r8, %rsi
        jb      .Lloop

        # restore callee-saved registers
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp

.done:
        ret
        .size   sort8,.-sort8
