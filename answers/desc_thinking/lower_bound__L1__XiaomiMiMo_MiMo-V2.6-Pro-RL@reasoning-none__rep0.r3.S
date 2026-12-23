        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %r15              # r15 = q
        movq    %rcx, %r14              # r14 = keys
        movq    %r8,  %r13              # r13 = idx

        xorl    %ebx, %ebx              # t = 0

        .p2align 4
.Ltloop:
        cmpq    %r15, %rbx
        jae     .Ldone

        movq    (%r14,%rbx,8), %r12     # r12 = key

        xorl    %r10d, %r10d            # lo = 0
        movq    %rdi, %r11              # hi = n

        .p2align 4
.Lbsloop:
        cmpq    %r11, %r10
        jae     .Lbsdone
        movq    %r10, %rax
        addq    %r11, %rax
        shrq    %rax                    # rax = mid = (lo+hi)/2
        movq    (%rsi,%rax,8), %rcx     # rcx = sorted[mid]
        cmpq    %r12, %rcx
        jge     .Lbs_hi
        leaq    1(%rax), %r10           # lo = mid + 1
        jmp     .Lbsloop
.Lbs_hi:
        movq    %rax, %r11              # hi = mid
        jmp     .Lbsloop

.Lbsdone:
        movq    %r11, (%r13,%rbx,8)     # idx[t] = hi

        incq    %rbx
        jmp     .Ltloop

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .section .note.GNU-stack, "", @progbits
