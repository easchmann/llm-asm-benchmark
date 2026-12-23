    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
.Lnext_key:
    movq    (%rcx), %r10            # key
    xorl    %r11d, %r11d            # lo = 0
    movq    %rdi, %rax              # hi = n

.Lsearch:
    cmpq    %r11, %rax
    je      .Lstore_result           # lo == hi

    leaq    (%r11,%rax,1), %r9
    shrq    $1, %r9                 # mid = (lo + hi) >> 1

    cmpq    %r10, (%rsi,%r9,8)
    jl      .Lelement_less           # sorted[mid] < key (signed)

    movq    %r9, %rax               # hi = mid
    jmp     .Lsearch

.Lelement_less:
    leaq    1(%r9), %r11            # lo = mid + 1
    jmp     .Lsearch

.Lstore_result:
    movq    %r11, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lnext_key

    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
