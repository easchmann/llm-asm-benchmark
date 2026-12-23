# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
#
# System V AMD64 ABI:
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Algorithm: one binary search per key, with the comparison/updates done
# branchlessly (cmp + cmov), so there is no unpredictable branch inside
# the search.  The searches of two neighbouring keys are interleaved in a
# single loop (two independent cmov chains and two independent loads), which
# hides the array load latency and roughly doubles the throughput.
#
# The search is executed for exactly bitlen(n) = floor(log2(n))+1 iterations.
# Each iteration at least halves the interval length hi-lo, hence after
# bitlen(n) steps lo == hi == result for every key (result is n when the key
# exceeds all elements).  Because the iteration count is fixed and shared by
# the two interleaved searches, the load index is clamped to n-1; when the
# search has already converged to n, the clamped step is a no-op (the "done"
# state is stable), so the result stays correct and no out-of-range read is
# ever performed.
#
# Register allocation:
#   rsi  sorted (base for the loads)
#   rdi  n-1                (clamp bound; n = rdi+1)
#   rdx  step count = bitlen(n)
#   r10  keys read cursor
#   r8   idx write cursor
#   r14  remaining pair count
#   r15  q (only its parity is needed)
#   r9   step counter (per key group)
#   r11  mid (temporary)
#   rax / rcx / r12  key 0, lo 0, hi 0
#   rbx / rbp / r13  key 1, lo 1, hi 1

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4
lower_bound:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r15          # r15 = q
    shrq    %rdx                # rdx = q >> 1   (number of key pairs)
    movq    %rdx, %r14          # r14 = pairs left
    bsrq    %rdi, %rdx          # rdx = floor(log2 n)
    incq    %rdx                # rdx = floor(log2 n) + 1 = bitlen(n)
    leaq    -1(%rdi), %rdi      # rdi = n - 1  (max legal index)
    movq    %rcx, %r10          # r10 = keys cursor

    testq   %r14, %r14
    jz      .Ltail

    .p2align 4
.Lpair:
    movq    (%r10), %rax        # key 0
    movq    8(%r10), %rbx       # key 1
    addq    $16, %r10
    xorl    %ecx, %ecx          # lo 0 = 0
    xorl    %ebp, %ebp          # lo 1 = 0
    leaq    1(%rdi), %r12       # hi 0 = n
    leaq    1(%rdi), %r13       # hi 1 = n
    movq    %rdx, %r9           # step counter

    .p2align 4
.Lstep:
    # ---- binary search step for key 0 ----
    leaq    (%rcx,%r12), %r11   # lo + hi
    shrq    %r11                # mid
    cmpq    %rdi, %r11
    cmova   %rdi, %r11          # clamp index to <= n-1 (case lo == hi == n)
    cmpq    %rax, (%rsi,%r11,8) # sorted[mid] ? key
    cmovge  %r11, %r12          # sorted[mid] >= key  -> hi = mid
    leaq    1(%r11), %r11
    cmovl   %r11, %rcx          # sorted[mid] <  key  -> lo = mid+1

    # ---- binary search step for key 1 ----
    leaq    (%rbp,%r13), %r11
    shrq    %r11
    cmpq    %rdi, %r11
    cmova   %rdi, %r11
    cmpq    %rbx, (%rsi,%r11,8)
    cmovge  %r11, %r13
    leaq    1(%r11), %r11
    cmovl   %r11, %rbp

    decq    %r9
    jnz     .Lstep

    movq    %rcx, (%r8)         # idx[i]     = result 0
    movq    %rbp, 8(%r8)        # idx[i+1]   = result 1
    addq    $16, %r8
    decq    %r14
    jnz     .Lpair

.Ltail:
    testq   $1, %r15            # odd q -> one key left over
    jz      .Ldone
    movq    (%r10), %rax
    xorl    %ecx, %ecx
    leaq    1(%rdi), %r12
    movq    %rdx, %r9
.Lstep1:
    leaq    (%rcx,%r12), %r11
    shrq    %r11
    cmpq    %rdi, %r11
    cmova   %rdi, %r11
    cmpq    %rax, (%rsi,%r11,8)
    cmovge  %r11, %r12
    leaq    1(%r11), %r11
    cmovl   %r11, %rcx
    decq    %r9
    jnz     .Lstep1
    movq    %rcx, (%r8)

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
