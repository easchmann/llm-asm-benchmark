        .globl  sort8
        .text
        .type   sort8,@function

# void sort8(long n, long *a)
#   %rdi = n, %rsi = a
sort8:
        testq   %rdi, %rdi
        jle     .Lret

        pushq   %rbp
        movq    %rsp, %rbp

        movq    %rsi, %r8
        leaq    (%rsi,%rdi,8), %r9

.Lgroup:
        cmpq    %r9, %r8
        jge     .Ldone

        # insertion sort 8 elements at %r8
        movq    $1, %rcx
.Li:
        cmpq    $8, %rcx
        jge     .Lnext
        movq    (%r8,%rcx,8), %rax
        movq    %rcx, %rdx
.Lj:
        testq   %rdx, %rdx
        jle     .Lset
        leaq    -1(%rdx), %r10
        movq    (%r8,%r10,8), %r11
        cmpq    %r11, %rax
        jge     .Lset
        movq    %r11, (%r8,%rdx,8)
        movq    %r10, %rdx
        jmp     .Lj
.Lset:
        movq    %rax, (%r8,%rdx,8)
        incq    %rcx
        jmp     .Li

.Lnext:
        addq    $64, %r8
        jmp     .Lgroup

.Ldone:
        movq    %rbp, %rsp
        popq    %rbp
.Lret:
        ret
