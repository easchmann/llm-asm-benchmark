/* lower_bound.S
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64 arguments:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Register use:
 *   r9  = t (key index)        r10 = current key
 *   r11 = lo                   rax = hi
 *   r12 = mid (callee-saved, pushed/popped)
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    push    %r12
    xor     %r9d, %r9d                 # t = 0

.Louter:
    cmp     %rdx, %r9                  # t vs q
    jge     .Ldone

    mov     (%rcx,%r9,8), %r10         # key = keys[t]
    xor     %r11d, %r11d               # lo = 0
    mov     %rdi, %rax                 # hi = n

.Lsearch:
    cmp     %rax, %r11                 # lo vs hi
    jge     .Lstore                    # while (lo < hi)

    mov     %rax, %r12                 # mid = lo + (hi - lo) / 2
    sub     %r11, %r12
    shr     $1, %r12
    add     %r11, %r12

    cmp     %r10, (%rsi,%r12,8)       # flags from sorted[mid] - key
    jl      .Lless                     # if sorted[mid] < key

    mov     %r12, %rax                 # hi = mid
    jmp     .Lsearch

.Lless:
    lea     1(%r12), %r11              # lo = mid + 1
    jmp     .Lsearch

.Lstore:
    mov     %r11, (%r8,%r9,8)          # idx[t] = lo
    inc     %r9
    jmp     .Louter

.Ldone:
    pop     %r12
    ret

    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
