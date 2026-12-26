# sort8: sort each group of 8 consecutive longs in place
# void sort8(long n, long *a);
#   %rdi = n, %rsi = a  (System V AMD64)
        .text
        .globl  sort8
        .type   sort8, @function
sort8:
        testq   %rdi, %rdi
        jle     .done

        # r8  = &a[n]
        leaq    (%rsi,%rdi,8), %r8

        # rax = offset from &a[n] to &a[group]: from 0 down to -(n-1)*8
        xorl    %eax, %eax

.Lgroup:
        # b0 = a[group+0], b1 = a[group+1], b2 = a[group+2], b3 = a[group+3]
        movq    (%r8,%rax), %rdi
        movq    8(%r8,%rax), %rsi
        movq    16(%r8,%rax), %rdx
        movq    24(%r8,%rax), %rcx
        # b4 = a[group+4], b5 = a[group+5], b6 = a[group+6], b7 = a[group+7]
        movq    32(%r8,%rax), %r9
        movq    40(%r8,%rax), %r10
        movq    48(%r8,%rax), %r11
        movq    56(%r8,%rax), %rbx

        # ---------- sorting network (Bose-Nelson, 19 compare-exchange) ----------
        # (i,j): min(bi,bj) -> bi , max(bi,bj) -> bj

        # (0,1)
        movq    %rdi, %r12
        cmpq    %rsi, %rdi
        cmovg   %rsi, %rdi
        cmovg   %r12, %rsi
        # (2,3)
        movq    %rdx, %r12
        cmpq    %rcx, %rdx
        cmovg   %rcx, %rdx
        cmovg   %r12, %rcx
        # (4,5)
        movq    %r9, %r12
        cmpq    %r10, %r9
        cmovg   %r10, %r9
        cmovg   %r12, %r10
        # (6,7)
        movq    %r11, %r12
        cmpq    %rbx, %r11
        cmovg   %rbx, %r11
        cmovg   %r12, %rbx

        # (0,2)
        movq    %rdi, %r12
        cmpq    %rdx, %rdi
        cmovg   %rdx, %rdi
        cmovg   %r12, %rdx
        # (1,3)
        movq    %rsi, %r12
        cmpq    %rcx, %rsi
        cmovg   %rcx, %rsi
        cmovg   %r12, %rcx
        # (4,6)
        movq    %r9, %r12
        cmpq    %r11, %r9
        cmovg   %r11, %r9
        cmovg   %r12, %r11
        # (5,7)
        movq    %r10, %r12
        cmpq    %rbx, %r10
        cmovg   %rbx, %r10
        cmovg   %r12, %rbx

        # (0,4)
        movq    %rdi, %r12
        cmpq    %r9, %rdi
        cmovg   %r9, %rdi
        cmovg   %r12, %r9
        # (3,7)
        movq    %rcx, %r12
        cmpq    %rbx, %rcx
        cmovg   %rbx, %rcx
        cmovg   %r12, %rbx

        # (2,6)
        movq    %rdx, %r12
        cmpq    %r11, %rdx
        cmovg   %r11, %rdx
        cmovg   %r12, %r11
        # (1,5)
        movq    %rsi, %r12
        cmpq    %r10, %rsi
        cmovg   %r10, %rsi
        cmovg   %r12, %r10

        # (0,2)
        movq    %rdi, %r12
        cmpq    %rdx, %rdi
        cmovg   %rdx, %rdi
        cmovg   %r12, %rdx
        # (4,6)
        movq    %r9, %r12
        cmpq    %r11, %r9
        cmovg   %r11, %r9
        cmovg   %r12, %r11

        # (1,4)
        movq    %rsi, %r12
        cmpq    %r9, %rsi
        cmovg   %r9, %rsi
        cmovg   %r12, %r9
        # (3,5)
        movq    %rcx, %r12
        cmpq    %r10, %rcx
        cmovg   %r10, %rcx
        cmovg   %r12, %r10

        # (2,4)
        movq    %rdx, %r12
        cmpq    %r9, %rdx
        cmovg   %r9, %rdx
        cmovg   %r12, %r9
        # (3,6)
        movq    %rcx, %r12
        cmpq    %r11, %rcx
        cmovg   %r11, %rcx
        cmovg   %r12, %r11

        # (3,4)
        movq    %rcx, %r12
        cmpq    %r9, %rcx
        cmovg   %r9, %rcx
        cmovg   %r12, %r9
        # (5,6)
        movq    %r10, %r12
        cmpq    %r11, %r10
        cmovg   %r11, %r10
        cmovg   %r12, %r11

        # ---------- store ----------
        movq    %rdi, (%r8,%rax)
        movq    %rsi, 8(%r8,%rax)
        movq    %rdx, 16(%r8,%rax)
        movq    %rcx, 24(%r8,%rax)
        movq    %r9, 32(%r8,%rax)
        movq    %r10, 40(%r8,%rax)
        movq    %r11, 48(%r8,%rax)
        movq    %rbx, 56(%r8,%rax)

        subq    $64, %rax
        jnz     .Lgroup

.done:
        ret
        .size   sort8, .-sort8
