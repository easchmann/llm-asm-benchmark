    .text
    .p2align 4
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    pushq   %rbx
    movq    %rdi, %rbx              # preserve n

.Lnext_key:
    movq    (%rcx), %r9             # key
    xorl    %r10d, %r10d            # lo = 0
    movq    %rbx, %r11              # hi = n

.Lsearch:
    cmpq    %r10, %r11
    jbe     .Lstore                 # finished when hi == lo

    # mid = lo + (hi - lo) / 2
    movq    %r11, %rax
    subq    %r10, %rax
    shrq    %rax
    addq    %r10, %rax

    leaq    1(%rax), %rdi           # mid + 1
    cmpq    %r9, (%rsi,%rax,8)      # compare sorted[mid] with key

    # If sorted[mid] < key: lo = mid + 1.
    # Otherwise:            hi = mid.
    cmovl   %rdi, %r10
    cmovge  %rax, %r11
    jmp     .Lsearch

.Lstore:
    movq    %r10, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lnext_key

    popq    %rbx
    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
