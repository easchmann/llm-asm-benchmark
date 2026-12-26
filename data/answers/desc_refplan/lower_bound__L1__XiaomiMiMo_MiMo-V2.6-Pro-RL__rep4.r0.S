# x86-64 GNU assembler, AT&T syntax, System V AMD64 ABI
#
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
#
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# For every key: idx[t] = smallest i in [0,n] with i==n or sorted[i] >= key.

        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        # All registers used below are caller-saved (rdi,rsi,rdx,rcx,r8,r9,r10,r11,rax),
        # so nothing needs to be preserved/restored and no stack frame is created.

        testq   %rdx, %rdx
        jle     .Ldone                  # q >= 1 in practice, but stay safe

.Lnext_key:
        movq    (%rcx), %r10            # r10 = keys[t] (the search key)
        xorl    %r11d, %r11d            # r11 = lo = 0
        movq    %rdi, %rax              # rax = hi = n
        jmp     .Lcheck

.Lbody:
        # mid = lo + ((hi - lo) >> 1)   (equivalent to (lo+hi)>>1 but cannot overflow)
        movq    %rax, %r9
        subq    %r11, %r9
        shrq    %r9                     # hi >= lo, so the unsigned shift is exact
        addq    %r11, %r9               # r9 = mid,  0 <= mid < hi <= n  (sorted[mid] is in range)

        # if (sorted[mid] < key) lo = mid + 1; else hi = mid;
        # cmp computes (sorted[mid] - key); signed comparison (values are signed longs)
        cmpq    %r10, (%rsi,%r9,8)
        jge     .Lgo_left               # sorted[mid] >= key  ->  hi = mid
        leaq    1(%r9), %r11            # lo = mid + 1
        jmp     .Lcheck

.Lgo_left:
        movq    %r9, %rax               # hi = mid

.Lcheck:
        cmpq    %rax, %r11              # lo - hi
        jb      .Lbody                  # while (lo < hi)

        movq    %r11, (%r8)             # idx[t] = lo
        addq    $8, %rcx                # next key
        addq    $8, %r8                 # next output slot
        decq    %rdx                    # one query done
        jnz     .Lnext_key

.Ldone:
        ret
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
