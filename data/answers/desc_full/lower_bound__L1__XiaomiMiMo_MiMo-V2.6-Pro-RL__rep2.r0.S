        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#   rdi = n (signed long)
#   rsi = sorted (const long *)
#   rdx = q (long)
#   rcx = keys (const long *)
#   r8  = idx (long *)
lower_bound:
        # ---- choose the vectorized path only where it pays off ----
        # n in [1,128] and q >= 8
        testq   %rdi, %rdi
        jz      .Lscalar
        cmpq    $128, %rdi
        ja      .Lscalar
        cmpq    $8, %rdx
        jb      .Lscalar

        # ---- AVX2 batching: 4 queries per vector iteration ----
        # For each t: idx[t] = #{ i : sorted[i] < keys[t] }
        .p2align 4
.Lvec_batch:
        vpxor   %ymm0, %ymm0, %ymm0         # acc[4] = 0
        vmovdqu (%rcx), %ymm1               # keys[t..t+3]
        movq    %rsi, %r10                  # walk through sorted
        movq    %rdi, %r11                  # remaining elements

        .p2align 4
.Lvec_elements:
        vpbroadcastq (%r10), %ymm2          # ymm2 = sorted[i] in all 4 lanes
        vpcmpgtq %ymm2, %ymm1, %ymm3        # ymm3 = (keys > sorted[i]) as 0/-1
        vpsubq  %ymm3, %ymm0, %ymm0         # acc += 1 for every true lane
        addq    $8, %r10
        decq    %r11
        jnz     .Lvec_elements

        vmovdqu %ymm0, (%r8)                # idx[t..t+3] = acc
        addq    $32, %rcx                   # advance the keys pointer
        addq    $32, %r8                    # advance the idx pointer
        subq    $4, %rdx                    # q_left -= 4
        cmpq    $4, %rdx
        jae     .Lvec_batch                 # still a full group of 4 queries

        # rdx now holds 0..3 tail queries, handled below.

        # ---- scalar branchless binary search per query ----
        .p2align 4
.Lscalar:
        testq   %rdx, %rdx
        jz      .Ldone

.Lscalar_loop:
        movq    (%rcx), %rax                # key = *keys
        addq    $8, %rcx                    # keys pointer advanced (rcx is scratch below)
        xorq    %r9, %r9                    # lo = 0
        movq    %rdi, %r10                  # hi = n   (search range [lo, hi))

        .p2align 4
.Liter:
        leaq    (%r9, %r10), %r11
        shrq    %r11                        # mid = (lo + hi) / 2
        cmpq    %rax, (%rsi, %r11, 8)       # flags := sorted[mid] - key
        leaq    1(%r11), %rcx               # mid + 1 (leaves flags unchanged)
        cmovl   %rcx, %r9                   # if sorted[mid] < key:  lo = mid + 1
        cmovge  %r11, %r10                  # if sorted[mid] >= key: hi = mid
        cmpq    %r9, %r10
        ja      .Liter                      # while (lo < hi)

        movq    %r9, (%r8)                  # idx[t] = lo
        addq    $8, %r8
        decq    %rdx
        jnz     .Lscalar_loop

.Ldone:
        vzeroupper
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
