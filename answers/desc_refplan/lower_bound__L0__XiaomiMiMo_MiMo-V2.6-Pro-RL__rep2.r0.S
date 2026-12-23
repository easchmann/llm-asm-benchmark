/*
 * lower_bound — double-loop scalar implementation (System V AMD64 ABI)
 *
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 * Registers:
 *   rdi = n        rsi = sorted     rdx = remaining keys (q)
 *   rcx = keys     r8  = idx
 *   r10 = current key
 *   r11 = lo       rax = hi         r9  = mid
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        test    %rdx, %rdx              # q >= 1 per spec, but be safe
        jle     .Ldone

.Lnext_key:
        movq    (%rcx), %r10            # key = keys[t]
        xorl    %r11d, %r11d            # lo = 0
        movq    %rdi, %rax              # hi = n
        jmp     .Lcheck

        .p2align 4
.Lbody:
        movq    %rax, %r9               # mid = lo + (hi - lo) / 2
        subq    %r11, %r9
        shrq    %r9                     # (hi - lo) >= 0, so logical shift is fine
        addq    %r11, %r9

        cmpq    %r10, (%rsi,%r9,8)      # flags = sorted[mid] - key
        jge     .Lhi                    # sorted[mid] >= key -> hi = mid
        leaq    1(%r9), %r11            # sorted[mid] <  key -> lo = mid + 1
        jmp     .Lcheck
.Lhi:
        movq    %r9, %rax               # hi = mid

.Lcheck:
        cmpq    %r11, %rax              # while (lo < hi)
        jg      .Lbody

        movq    %r11, (%r8)             # idx[t] = lo
        addq    $8, %rcx                # advance keys
        addq    $8, %r8                 # advance idx
        decq    %rdx                    # next key
        jnz     .Lnext_key

.Ldone:
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
