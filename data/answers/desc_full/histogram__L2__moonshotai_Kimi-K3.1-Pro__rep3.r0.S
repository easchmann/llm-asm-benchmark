        .text
        .globl  histogram
        .type   histogram, @function
histogram:
        # Arguments:
        #   rdi = n, rsi = data, rdx = nbins, rcx = hist
        movq    %rdi, %r8              # Preserve n
        movq    %rcx, %r9              # Preserve hist base address

        # Zero all nbins histogram entries.
        movq    %r9, %rdi
        movq    %rdx, %rcx
        xorl    %eax, %eax
        cld
        rep stosq

        # Count four elements per iteration when possible.
        cmpq    $4, %r8
        jb      .Lcount_tail

        .p2align 4
.Lcount_four:
        movq    0(%rsi), %rax
        incq    (%r9,%rax,8)
        movq    8(%rsi), %rdx
        incq    (%r9,%rdx,8)
        movq    16(%rsi), %rax
        incq    (%r9,%rax,8)
        movq    24(%rsi), %rdx
        incq    (%r9,%rdx,8)

        addq    $32, %rsi
        subq    $4, %r8
        cmpq    $4, %r8
        jae     .Lcount_four

.Lcount_tail:
        testq   %r8, %r8
        je      .Ldone

        .p2align 4
.Lcount_one:
        movq    (%rsi), %rax
        addq    $8, %rsi
        incq    (%r9,%rax,8)
        decq    %r8
        jne     .Lcount_one

.Ldone:
        ret
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
