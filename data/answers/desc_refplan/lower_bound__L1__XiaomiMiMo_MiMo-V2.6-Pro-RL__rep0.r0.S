# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V AMD64:  rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# For each query t: idx[t] = smallest i in [0, n] with (i == n or sorted[i] >= keys[t])
#
# Only caller-saved registers are used, nothing is saved on the stack.
# All comparisons are signed 64-bit comparisons (elements may be negative).

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        testq   %rdx, %rdx               # while q > 0
        jle     .Ldone

.Lkey:
        movq    (%rcx), %r10             # r10 = keys[t]
        xorl    %r11d, %r11d             # r11 = lo = 0
        movq    %rdi, %rax               # rax = hi = n

        .p2align 4
.Lsearch:                                # invariant: answer in [lo, hi]
        cmpq    %rax, %r11               # lo >= hi  ->  done
        jge     .Lstore

        leaq    (%r11,%rax), %r9
        shrq    $1, %r9                  # r9 = mid = (lo + hi) / 2  (logical shift)
        cmpq    %r10, (%rsi,%r9,8)       # sorted[mid] - key  (signed)
        jge     .Luhi                    # sorted[mid] >= key  ->  hi = mid

        leaq    1(%r9), %r11             # sorted[mid] < key   ->  lo = mid + 1
        jmp     .Lsearch

.Luhi:
        movq    %r9, %rax                # hi = mid
        jmp     .Lsearch

.Lstore:
        movq    %r11, (%r8)              # idx[t] = lo  (0 <= lo <= n)
        addq    $8, %rcx                 # next key
        addq    $8, %r8                  # next output slot
        decq    %rdx
        jnz     .Lkey

.Ldone:
        ret
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
