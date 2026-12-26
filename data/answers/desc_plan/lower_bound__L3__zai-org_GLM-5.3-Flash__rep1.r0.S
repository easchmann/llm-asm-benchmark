# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# AT&T syntax, x86-64 System V, GNU assembler.
# Vectorized with AVX2 (4 queries per batch, vpgatherqq), scalar cmov tail.
# No AVX-512, no external calls.

        .text
        .globl lower_bound
        .type  lower_bound, @function

#SYNOPSIS
#       rdi = n        (>= 1)
#       rsi = sorted   (n elements, non-decreasing)
#       rdx = q        (>= 1)
#       rcx = keys     (q elements)
#       r8  = idx      (q elements, output)

lower_bound:
        push %rbx
        push %r12
        push %r13
        push %r14
        push %r15
                            # callee-saved: rbx, r12, r13, r14, r15
        mov  %rdi, %rbx     # rbx = n
        mov  %rsi, %r12     # r12 = sorted
        mov  %rcx, %r13     # r13 = running keys pointer
        mov  %r8,  %r14     # r14 = running idx pointer

        mov  %rdx, %r9      # vq = q >> 2  (number of 4-key vector batches)
        shr  $2, %r9
        and  $3, %rsi       # sq = q & 3   (scalar tail count)

        bsr  %rbx, %r15     # r15 = K = floor(log2(n)) + 1
        inc  %r15           #        exactly K binary-search steps force lo == hi

        mov  $1, %rax
        vmovq %rax, %xmm0
        vpbroadcastq %xmm0, %ymm6    # ymm6 = vector of ones (for mid+1)
        vmovq %rbx, %xmm0
        vpbroadcastq %xmm0, %ymm8    # ymm8 = broadcast n (initial hi of each lane)

                            # ---- vector loop: batches of 4 keys ----
        test %r9, %r9
        jz .Ltail

.Lvloop:
        vmovdqu (%r13), %ymm0        # ymm0 = 4 keys
        vpxor  %xmm1, %xmm1, %xmm1   # ymm1 = lo = 0
        vmovdqa %ymm8, %ymm2         # ymm2 = hi = n
        mov   %r15, %rcx             # inner iteration counter = K

.Liloop:
        vpcmpgtq %ymm1, %ymm2, %ymm7 # ymm7 = (hi > lo): active-lane mask
        vmovdqa  %ymm7, %ymm5        # gather mask (destroyed by gather; rebuilt
                                     # from scratch every iteration)
        vpaddq   %ymm2, %ymm1, %ymm3 # lo + hi   (< 2^64: both in [0,n])
        vpsrlq   $1, %ymm3, %ymm3    # ymm3 = mid = (lo+hi) >> 1, mid <= n-1
        vpgatherqq %ymm5, (%r12,%ymm3,8), %ymm4
                                     # ymm4 = sorted[mid] only in active lanes;
                                     # masked (converged/overrange) lanes never
                                     # touch memory
        vpcmpgtq %ymm4, %ymm0, %ymm5 # ymm5 = (key > sorted[mid])
        vpand    %ymm7, %ymm5, %ymm5 # force dead lanes to "false"
        vpblendvb %ymm5, %ymm3, %ymm2, %ymm2
                                     # hi  = mask ? mid   : hi   (key <= value)
        vpaddq   %ymm6, %ymm3, %ymm4 # ymm4 = mid + 1
        vpblendvb %ymm5, %ymm4, %ymm1, %ymm1
                                     # lo  = mask ? mid+1 : lo   (key >  value)
        dec %rcx
        jnz .Liloop

        vmovdqu %ymm1, (%r14)        # store 4 results
        add $32, %r13
        add $32, %r14
        dec %r9
        jnz .Lvloop

                            # ---- scalar tail: 0..3 remaining keys ----
.Ltail:
        test %rsi, %rsi
        jz .Lend

.Lsloop:
        mov (%r13), %r9              # key
        xor %r10d, %r10d             # lo = 0
        mov %rbx, %r8                # hi = n
        mov %r15, %rcx               # K iterations
.Lsiloop:
        mov %r10, %rax
        add %r8, %rax
        shr $1, %rax                 # mid = (lo + hi) >> 1
        lea 1(%rax), %rdi            # mid + 1
        mov (%r12,%rax,8), %rdx      # value = sorted[mid]
        cmp %rdx, %r9                # key ? value
        cmovg %rdi, %r10             # key >  value  -> lo = mid + 1
        cmovle %rax, %r8             # key <= value  -> hi = mid
        dec %rcx
        jnz .Lsiloop
        mov %r10, (%r14)
        add $8, %r13
        add $8, %r14
        dec %rsi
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
