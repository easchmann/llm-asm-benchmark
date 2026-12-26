# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V x86-64: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
# All registers used are caller-saved; nothing is stored on the stack and
# no other function is called.

        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        testq   %rdx, %rdx              # q == 0? (q >= 1 by contract, but be safe)
        jle     .Ldone

        .p2align 4
.Lkey_loop:
        movq    (%rcx), %r10            # key = keys[t]
        xorl    %r11d, %r11d            # lo = 0
        movq    %rdi, %rax              # hi = n

        .p2align 4
.Lbin_loop:
        cmpq    %rax, %r11              # flags = lo - hi
        jge     .Lbin_done              # while (lo < hi)

        movq    %rax, %r9               # mid = lo + (hi - lo) / 2
        subq    %r11, %r9
        shrq    %r9                     # (hi - lo) >> 1  (unsigned: hi >= lo)
        addq    %r11, %r9

        cmpq    %r10, (%rsi,%r9,8)      # flags = sorted[mid] - key
        jge     .Lnot_less              # sorted[mid] >= key  ->  hi = mid
        leaq    1(%r9), %r11            # sorted[mid] <  key  ->  lo = mid + 1
        jmp     .Lbin_loop

.Lnot_less:
        movq    %r9, %rax               # hi = mid
        jmp     .Lbin_loop

.Lbin_done:
        movq    %r11, (%r8)             # idx[t] = lo
        addq    $8, %rcx                # keys++
        addq    $8, %r8                 # idx++
        decq    %rdx                    # --q
        jne     .Lkey_loop

.Ldone:
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
