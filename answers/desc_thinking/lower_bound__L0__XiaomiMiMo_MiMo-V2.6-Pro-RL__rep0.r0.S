        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4, 0x90

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# SysV args: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Register allocation:
#   rdi  = n                 (constant across the whole function)
#   rdx  = sorted (base)     (constant across the whole function)
#   rsi  = &keys[t]          (walking)
#   r9   = &keys[q]          (one past the end)
#   r8   = &idx[t]           (walking)
#   r11  = keys[t]
#   rax  = lo                (also the result)
#   r10  = hi
#   rcx  = mid / scratch

lower_bound:
        leaq    (%rcx,%rdx,8), %r9      # r9  = keys_end = &keys[q]
        movq    %rsi, %rdx              # rdx = sorted (base)
        movq    %rcx, %rsi              # rsi = &keys[t] (walking)

        .p2align 4, 0x90

.Lquery:                                # q >= 1, so a do-while loop is safe
        movq    (%rsi), %r11            # r11 = keys[t]
        addq    $8, %rsi
        xorl    %eax, %eax              # lo  = 0
        movq    %rdi, %r10              # hi  = n

        .p2align 4, 0x90

# Branchless lower-bound search.  Both bound updates are conditional moves, so
# there is no data-dependent branch inside this loop; every iteration performs
# exactly one load (in-bounds: lo <= mid < hi <= n is an invariant).
#
#   mid = (lo + hi) >> 1                (lo + hi <= 2*n, no 64-bit overflow)
#   if (sorted[mid] >= key) hi = mid;
#   if (sorted[mid] <  key) lo = mid + 1;
.Lsearch:
        cmpq    %r10, %rax              # lo ? hi
        jae     .Lstore                 # lo >= hi  ->  idx[t] = lo
        leaq    (%rax,%r10), %rcx       # lo + hi
        shrq    %rcx                    # mid = (lo + hi) / 2
        cmpq    %r11, (%rdx,%rcx,8)     # flags = sorted[mid] - key
        cmovge  %rcx, %r10              # sorted[mid] >= key -> hi = mid
        leaq    1(%rcx), %rcx           # mid + 1 (lea does not touch the flags)
        cmovl   %rcx, %rax              # sorted[mid] <  key -> lo = mid + 1
        jmp     .Lsearch

        .p2align 4, 0x90

.Lstore:
        movq    %rax, (%r8)             # idx[t] = lo
        addq    $8, %r8
        cmpq    %r9, %rsi
        jb      .Lquery

        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
