        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4

histogram:
        # rdi = n, rsi = data, rdx = nbins, rcx = hist

        xorl    %eax, %eax              # b = 0
.Lclear_loop:
        cmpq    %rax, %rdx              # while (b < nbins)
        jge     .Lclear_done
        movq    $0, (%rcx,%rax,8)       # hist[b] = 0
        incq    %rax
        jmp     .Lclear_loop
.Lclear_done:

        xorl    %eax, %eax              # i = 0
.Lcount_loop:
        cmpq    %rax, %rdi              # while (i < n)
        jge     .Ldone
        movq    (%rsi,%rax,8), %r8      # r8 = data[i]
        addq    $1, (%rcx,%r8,8)        # hist[data[i]] += 1
        incq    %rax
        jmp     .Lcount_loop
.Ldone:
        ret

        .size   histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
