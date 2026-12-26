    .text
    .globl lower_bound
    .type lower_bound, @function
    .p2align 4
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    movq    %rsi, %r9               # r9  = sorted
    movq    %rcx, %r10              # r10 = current key pointer
    movq    %rdx, %r11              # r11 = number of queries remaining

    testq   %r11, %r11
    jz      .Lreturn

    .p2align 4
.Lquery:
    movq    (%r10), %rcx            # rcx = key
    xorl    %eax, %eax              # rax = lo = 0
    movq    %rdi, %rdx              # rdx = hi = n

    .p2align 4
.Lsearch:
    cmpq    %rdx, %rax
    jae     .Lfound                 # lo >= hi

    movq    %rdx, %rsi
    subq    %rax, %rsi
    shrq    $1, %rsi
    addq    %rax, %rsi              # rsi = mid = lo + (hi - lo) / 2

    cmpq    %rcx, (%r9,%rsi,8)      # compare sorted[mid] with key
    jge     .Lmove_hi               # signed comparison

    leaq    1(%rsi), %rax           # sorted[mid] < key: lo = mid + 1
    jmp     .Lsearch

.Lmove_hi:
    movq    %rsi, %rdx              # sorted[mid] >= key: hi = mid
    jmp     .Lsearch

.Lfound:
    movq    %rax, (%r8)             # idx[t] = lo
    addq    $8, %r8
    addq    $8, %r10
    decq    %r11
    jnz     .Lquery

.Lreturn:
    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
