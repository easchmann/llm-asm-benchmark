/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 * System V AMD64:  rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For each key t: idx[t] = min { i in [0,n] : i == n || sorted[i] >= keys[t] }
 * (scalar binary search over the signed 64-bit values).
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    testq   %rdx, %rdx                  # q == 0 -> nothing to do (q >= 1 anyway)
    jle     .Ldone

    .p2align 4
.Lkey_loop:
    movq    (%rcx), %r10                # r10 = keys[t]
    xorl    %r11d, %r11d                # lo = 0
    movq    %rdi, %rax                  # hi = n

    .p2align 4
.Lsearch:
    cmpq    %rax, %r11                  # lo >= hi ?
    jge     .Lstore                     # then lo is the answer

    leaq    (%r11,%rax), %r9
    shrq    $1, %r9                     # mid = (lo + hi) / 2  (0 <= mid < hi <= n)

    cmpq    (%rsi,%r9,8), %r10          # key - sorted[mid]
    jle     .Lright                     # key <= sorted[mid] -> hi = mid
    leaq    1(%r9), %r11                # key >  sorted[mid] -> lo = mid + 1
    jmp     .Lsearch

.Lright:
    movq    %r9, %rax                   # hi = mid
    jmp     .Lsearch

.Lstore:
    movq    %r11, (%r8)                 # idx[t] = lo
    addq    $8, %rcx                    # next key
    addq    $8, %r8                     # next output slot
    decq    %rdx                        # one key done
    jnz     .Lkey_loop

.Ldone:
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
