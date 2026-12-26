# x86-64 (System V) implementation of
#   void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For each key t: idx[t] = min { i in [0, n] : i = n or sorted[i] >= keys[t] }
#
# Registers (plan):
#   rdi = n, rsi = sorted, rdx = remaining keys (q), rcx = keys ptr, r8 = idx ptr
#   r10 = current key, r11 = lo, rax = hi, r9 = mid
# Only caller-saved registers are used, so nothing is saved/restored.

        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        # Nothing to do if q == 0 (the spec guarantees q >= 1, but this is safe).
.Lkey_loop:
        testq   %rdx, %rdx
        jz      .Ldone

        movq    (%rcx), %r10            # r10 = key
        xorl    %r11d, %r11d            # lo = 0
        movq    %rdi, %rax              # hi = n

        # Invariant: 0 <= lo <= hi <= n and the answer is in [lo, hi].
.Lbin:
        cmpq    %rax, %r11              # lo ? hi
        jae     .Lstore                 # lo >= hi  ->  done, answer = lo

        leaq    (%r11, %rax), %r9       # lo + hi (cannot overflow: both <= n)
        shrq    $1, %r9                 # mid = (lo + hi) >> 1 (logical)

        cmpq    %r10, (%rsi, %r9, 8)    # sorted[mid] - key
        jge     .Lhi                    # sorted[mid] >= key -> hi = mid
        leaq    1(%r9), %r11            # lo = mid + 1
        jmp     .Lbin
.Lhi:
        movq    %r9, %rax               # hi = mid
        jmp     .Lbin

.Lstore:
        movq    %r11, (%r8)             # idx[t] = lo
        addq    $8, %rcx                # ++keys
        addq    $8, %r8                 # ++idx
        decq    %rdx                    # --q
        jmp     .Lkey_loop

.Ldone:
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack, "", @progbits
