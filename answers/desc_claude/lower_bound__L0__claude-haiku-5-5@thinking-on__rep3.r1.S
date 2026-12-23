/* lower_bound.S
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64 arguments:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Only caller-saved registers are used (rax, rcx, rdx, rsi, rdi, r8-r11),
 * so no callee-saved state needs to be preserved. No calls are made.
 *
 * Register use:
 *   rdi = n (hi reset value)     rsi = sorted base
 *   rdx = remaining query count  rcx = pointer to keys[t]
 *   r8  = pointer to idx[t]      r9  = mid
 *   r10 = key                    r11 = hi
 *   rax = lo
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    testq   %rdx, %rdx
    jle     .Ldone                  # nothing to do if q <= 0

.Louter:
    movq    (%rcx), %r10            # r10 = keys[t]
    xorl    %eax, %eax              # lo = 0
    movq    %rdi, %r11              # hi = n

.Lsearch:
    cmpq    %r11, %rax              # lo < hi ?
    jge     .Lstore

    movq    %r11, %r9               # mid = lo + (hi - lo) / 2
    subq    %rax, %r9
    shrq    $1, %r9                 # hi - lo >= 0, so logical shift is correct
    addq    %rax, %r9

    cmpq    %r10, (%rsi,%r9,8)      # flags from sorted[mid] - key
    jl      .Lless                  # sorted[mid] < key

    movq    %r9, %r11               # hi = mid
    jmp     .Lsearch

.Lless:
    leaq    1(%r9), %rax            # lo = mid + 1
    jmp     .Lsearch

.Lstore:
    movq    %rax, (%r8)             # idx[t] = lo
    addq    $8, %rcx                # advance keys pointer
    addq    $8, %r8                 # advance idx pointer
    decq    %rdx                    # one fewer query remaining
    jnz     .Louter

.Ldone:
    ret

    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
