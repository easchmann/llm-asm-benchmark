# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# GNU as, AT&T syntax, x86-64 System V.  AVX2 vector search (4 keys per batch,
# vpgatherqq) plus a branchless cmov scalar tail.  No AVX-512, no calls.
#
# Fix vs. previous attempt: the two vpandn me of the lane-update block had
# their source operands swapped.  vpandn dst, a, b (AT&T) means dst = ~a & b,
# so to compute "~p & mid" the operands must be (mid, p, dst), not (p, mid, dst).
# The old code computed ~mid & p / ~lo & p, which corrupted hi and lo and made
# the search collapse to 0 for almost every key.

        .text
        .globl lower_bound
        .type  lower_bound, @function

# rdi = n      (>= 1)
# rsi = sorted (n elements, non-decreasing)
# rdx = q      (>= 1)
# rcx = keys   (q elements)
# r8  = idx    (q elements, output)

lower_bound:
        push %rbx
        push %r12
        push %r13
        push %r14
        push %r15

        mov  %rdi, %rbx            # rbx  = n
        mov  %rsi, %r12            # r12  = sorted base
        mov  %rcx, %r13            # r13  = running keys pointer
        mov  %r8,  %r14            # r14  = running idx pointer

        mov  %rdx, %r9             # r9   = q >> 2  (number of 4-key batches)
        shr  $2, %r9
        and  $3, %rdx              # rdx  = q & 3   (scalar tail count)

        bsr  %rbx, %r15            # r15  = K = floor(log2(n)) + 1 iterations,
        inc  %r15                  #        enough to force lo == hi everywhere

        mov  $1, %rax
        vmovq %rax, %xmm0
        vpbroadcastq %xmm0, %ymm6  # ymm6 = vector of ones (for mid + 1)
        vmovq %rbx, %xmm0
        vpbroadcastq %xmm0, %ymm8  # ymm8 = broadcast n (initial hi per batch)

                            # ---- vector loop: batches of 4 keys ----
        test %r9, %r9
        jz .Ltail

.Lvloop:
        vmovdqu (%r13), %ymm0      # ymm0 = 4 keys
        vpxor %xmm1, %xmm1, %xmm1  # ymm1 = lo = 0
        vmovdqa %ymm8, %ymm2       # ymm2 = hi = n
        mov %r15, %rcx             # exactly K inner iterations

.Liloop:
        vpcmpgtq %ymm1, %ymm2, %ymm7
                                   # ymm7 = (hi > lo) per qword: active-lane mask
        vpaddq %ymm2, %ymm1, %ymm3
        vpsrlq $1, %ymm3, %ymm3    # ymm3 = mid = (lo+hi) >> 1, mid <= n-1 active
        vmovdqa %ymm7, %ymm5       # gather mask (destroyed by gather, rebuilt)
        vpgatherqq %ymm5, (%r12,%ymm3,8), %ymm4
                                   # ymm4 = sorted[mid] in active lanes only
        vpcmpgtq %ymm4, %ymm0, %ymm5
                                   # ymm5 = (key > sorted[mid])
        vpand %ymm7, %ymm5, %ymm5  # p   = key > value, dead lanes forced false
        vpaddq %ymm6, %ymm3, %ymm4 # ymm4 = mid + 1

        vpandn %ymm3, %ymm5, %ymm9 # ymm9 = ~p & mid
        vpand  %ymm5, %ymm2, %ymm10
        vpor   %ymm9, %ymm10, %ymm2
                                   # hi  = p ? hi : mid        (key <= value)
        vpandn %ymm1, %ymm5, %ymm10
                                   # ymm10 = ~p & lo
        vpand  %ymm5, %ymm4, %ymm9 # ymm9 = p & (mid+1)
        vpor   %ymm9, %ymm10, %ymm1
                                   # lo  = p ? mid+1 : lo      (key >  value)
        dec %rcx
        jnz .Liloop

        vmovdqu %ymm1, (%r14)      # store 4 results
        add  $32, %r13
        add  $32, %r14
        dec  %r9
        jnz .Lvloop

                            # ---- scalar tail: 0..3 remaining keys ----
.Ltail:
        test %rdx, %rdx
        jz .Lend

.Lsloop:
        mov (%r13), %r9            # key
        xor %r10d, %r10d           # lo = 0
        mov %rbx, %r8              # hi = n
        mov %r15, %rcx             # K iterations
.Lsiloop:
        mov %r10, %rax
        add %r8, %rax
        shr $1, %rax               # mid = (lo + hi) >> 1
        lea 1(%rax), %rdi          # mid + 1
        mov (%r12,%rax,8), %r11    # value = sorted[mid]
        cmp %r11, %r9              # key ? value   (signed)
        cmovg %rdi, %r10           # key >  value  -> lo = mid + 1
        cmovle %rax, %r8           # key <= value  -> hi = mid
        dec %rcx
        jnz .Lsiloop
        mov %r10, (%r14)
        add $8, %r13
        add $8, %r14
        dec %rdx
        jnz .Lsloop

.Lend:
        vzeroupper
        pop %r15
        pop %r14
        pop %r13
        pop %r12
        pop %rbx
        ret
        .size lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
