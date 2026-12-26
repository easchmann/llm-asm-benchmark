/* lower_bound: for each key, index of first element >= key (or n).
 * System V ABI:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 */
    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    pushq   %rbx
    xorl    %r9d, %r9d              # t = 0
    testq   %rdx, %rdx
    jle     .Ldone

.Lloop:
    movq    (%rcx,%r9,8), %r10      # key = keys[t]
    xorl    %eax, %eax              # lo = 0
    movq    %rdi, %r11              # hi = n

.Lsearch:
    cmpq    %r11, %rax              # while (lo < hi)
    jae     .Lstore
    movq    %r11, %rbx              # mid = lo + ((hi - lo) >> 1)  (no overflow)
    subq    %rax, %rbx
    shrq    %rbx
    addq    %rax, %rbx
    cmpq    %r10, (%rsi,%rbx,8)     # sorted[mid] >= key ?
    jge     .Lleft
    leaq    1(%rbx), %rax           # lo = mid + 1
    jmp     .Lsearch
.Lleft:
    movq    %rbx, %r11              # hi = mid
    jmp     .Lsearch

.Lstore:
    movq    %rax, (%r8,%r9,8)       # idx[t] = lo
    incq    %r9
    cmpq    %rdx, %r9
    jb      .Lloop

.Ldone:
    popq    %rbx
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
