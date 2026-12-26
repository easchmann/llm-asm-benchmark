# ---------------------------------------------------------------------------
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
#
# System V AMD64 ABI argument registers:
#   %rdi : n      -- number of elements in sorted[]
#   %rsi : sorted -- non-decreasing array of n longs (may contain duplicates)
#   %rdx : q      -- number of keys
#   %rcx : keys   -- array of q longs
#   %r8  : idx    -- output array of q longs
#
# Semantics:  idx[t] = #{ i in [0,n) : sorted[i] < keys[t] }   (the lower bound)
#
# Algorithm: for every key we build the answer bit by bit.  pos starts at 0 and
# we try to add each power of two from the largest one still <= n down to 1.
# The candidate x = pos + bit is clamped to n, therefore x-1 is always a valid
# index into sorted[].  We set pos = x exactly when sorted[x-1] < key.  Since
# the indices whose element is < key form a prefix, this reconstructs the
# lower bound exactly.  The loop performs fls(n) iterations and is entirely
# predicated (cmov), i.e. free of data dependent branches.
#
# Register use:
#   %rdi : n                  (read only)
#   %rsi : sorted             (read only)
#   %rdx : remaining queries  (loop counter)
#   %r8  : walking pointer into idx[]
#   %r9  : walking pointer into keys[]
#   %rbx : largest power of two <= n   (callee saved: pushed/popped once)
#   %rax : pos   %rcx : bit   %r10 : x   %r11 : current key
#
        .text
        .globl  lower_bound
        .type   lower_bound, @function

        .p2align 4
lower_bound:
        push    %rbx                    # callee saved, keeps the top power of two
        test    %rdx, %rdx
        jz      .Lreturn

        mov     %rcx, %r9               # %r9 = keys (walking pointer)

        mov     $1, %ebx
        bsr     %rdi, %ecx              # ecx = index of the MSB of n
        shl     %cl, %rbx               # %rbx = 1UL << that index (n >= 1)

        .p2align 4
.Lquery:
        mov     (%r9), %r11             # %r11 = keys[i]
        xor     %eax, %eax              # pos = 0
        mov     %rbx, %rcx              # bit = top power of two

        .p2align 4
.Lbits:
        lea     (%rax,%rcx), %r10       # x = pos + bit
        cmp     %rdi, %r10              # x ? n
        cmova   %rdi, %r10              # x = min(x, n)   -> x-1 is always in bounds
        cmp     %r11, -8(%rsi,%r10,8)   # sorted[x-1] ? key
        cmovl   %r10, %rax              # pos = x  if sorted[x-1] < key
        shr     %rcx                    # bit >>= 1
        jnz     .Lbits

        mov     %rax, (%r8)             # idx[i] = pos
        prefetcht0 8*8(%r9)             # warm up the next cache line of keys[]
        add     $8, %r9
        add     $8, %r8
        dec     %rdx
        jnz     .Lquery

.Lreturn:
        pop     %rbx
        ret

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
