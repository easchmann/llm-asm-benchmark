# ---------------------------------------------------------------------------
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
#
# System V AMD64ABI argument registers:
#   %rdi : n      -- number of elements in sorted[]
#   %rsi : sorted -- non-decreasing array of n longs (duplicates allowed)
#   %rdx : q      -- number of queries
#   %rcx : keys   -- array of q longs
#   %r8  : idx    -- output array of q longs  (idx[t] = lower_bound of keys[t])
#
# The set { i : sorted[i] < key } is the prefix [0, answer), therefore
#   sorted[x-1] < key   <=>   x <= answer.
# We reconstruct `answer` bit by bit: starting from pos = 0 and bit = highest
# power of two <= n, we try x = pos + bit (clamped to n) and advance pos to x
# exactly when sorted[x-1] < key.  Restoring invariant at each step:
#   0 <= answer - pos < 2*bit,   so after bit >>= 1 we still have
#   0 <= answer - pos < 2*bit'.  When bit reaches 0, pos == answer.
# All decisions are branchless (cmov).
#
# Register use:
#   %rdi : n                 (invariant)
#   %rsi : sorted            (invariant)
#   %rdx : outstanding queries (loop counter)
#   %r9  : walking pointer into keys[]
#   %r8  : walking pointer into idx[]
#   %rbx : largest power of two <= n   (callee saved)
#   %rax : pos    %rcx : bit    %r10 : x    %r11 : current key
#
        .text
        .globl  lower_bound
        .type   lower_bound, @function

        .p2align 4
lower_bound:
        push    %rbx                    # callee saved: holds the top power of two
        test    %rdx, %rdx
        jz      .Lreturn

        mov     %rcx, %r9               # %r9 = keys (walking pointer)

        mov     $1, %rbx
        bsr     %rdi, %rcx              # rcx = index of MSB of n   (n >= 1)
        shl     %cl, %rbx               # %rbx = 1UL << rcx = highest pow2 <= n

        .p2align 4
.Lquery:
        mov     (%r9), %r11             # %r11 = keys[i]
        xor     %eax, %eax              # pos = 0
        mov     %rbx, %rcx              # bit = highest power of two

        .p2align 4
.Lbits:
        lea     (%rax,%rcx), %r10       # x = pos + bit
        cmp     %rdi, %r10              # x ? n
        cmova   %rdi, %r10              # x = min(x, n)  -> x-1 always in bounds
        cmp     %r11, -8(%rsi,%r10,8)   # sorted[x-1] ? key
        cmovl   %r10, %rax              # pos = x  if sorted[x-1] < key
        shr     $1, %rcx                # bit >>= 1
        jnz     .Lbits

        mov     %rax, (%r8)             # idx[i] = pos = answer
        add     $8, %r9                 # next key
        add     $8, %r8                 # next result slot
        dec     %rdx
        jnz     .Lquery

.Lreturn:
        pop     %rbx
        ret

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
