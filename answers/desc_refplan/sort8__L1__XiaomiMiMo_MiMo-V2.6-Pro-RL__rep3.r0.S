        .text
        .globl  sort8
        .type   sort8, @function

sort8:
        # rdi = n, rsi = a
        shrq    $3, %rdi                # number of groups of 8
        testq   %rdi, %rdi
        je      .Ldone

.Lgroup:
        # insertion sort of the 8 elements at (%rsi)
        movq    $1, %rcx                # i = 1
.Li:
        movq    (%rsi,%rcx,8), %rax     # key = a[i]
        movq    %rcx, %rdx
        decq    %rdx                    # j = i - 1

.Lj:
        testq   %rdx, %rdx
        js      .Linsert                # j < 0  ->  done with inner loop
        movq    (%rsi,%rdx,8), %r8      # t = a[j]  (always inside the group)
        cmpq    %rax, %r8               # a[j] ? key  (signed)
        jle     .Linsert                # a[j] <= key -> insert here
        movq    %r8, 8(%rsi,%rdx,8)     # a[j+1] = a[j]
        decq    %rdx
        jmp     .Lj

.Linsert:
        incq    %rdx                    # j + 1
        movq    %rax, (%rsi,%rdx,8)     # a[j+1] = key

        incq    %rcx
        cmpq    $8, %rcx
        jl      .Li

        addq    $64, %rsi               # next group of 8 longs
        decq    %rdi
        jne     .Lgroup

.Ldone:
        ret

        .size   sort8, .-sort8
        .section .note.GNU-stack,"",@progbits
