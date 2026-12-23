/* lower_bound.S
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64 arguments:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    xorl    %r9d, %r9d              # t = 0
    testq   %rdx, %rdx
    jle     .Ldone                  # nothing to do if q <= 0

.Louter:
    movq    (%rcx,%r9,8), %r10      # r10 = keys[t]
    xorl    %eax, %eax              # lo = 0
    movq    %rdi, %r11              # hi = n

.Lsearch:
    cmpq    %r11, %rax              # lo < hi ?
    jge     .Lstore

    movq    %r11, %r12              # mid = lo + (hi - lo) / 2
    subq    %rax, %r12
    shrq    $1, %r12                # hi - lo >= 0, so logical shift is correct
    addq    %rax, %r12

    movq    (%rsi,%r12,8), %r13     # r13 = sorted[mid]
    cmpq    %r10, %r13              # flags from r13 - r10
    jl      .Lless                  # sorted[mid] < key

    movq    %r12, %r11              # hi = mid
    jmp     .Lsearch

.Lless:
    leaq    1(%r12), %rax           # lo = mid + 1
    jmp     .Lsearch

.Lstore:
    movq    %rax, (%r8,%r9,8)       # idx[t] = lo
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Louter

.Ldone:
    ret

    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
