# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For every key t:  idx[t] = min { i : i = n or sorted[i] >= keys[t] }
#
# Approach: for every query run a branchless binary-lifting search: start
# with d = 0 and with step = 1 << floor(log2(n)) (the largest power of two
# <= n).  For step = 2^j ... 1:
#
#       m = min(d + step, n)
#       if (sorted[m-1] < key) d = m
#
# After all steps d is exactly the lower bound.  Mapping m-1 is always a
# valid index (1 <= m <= n), and the clamping of m both keeps the read
# inside the array and makes the step a no-op again when d has already
# reached the answer, so no early exit is needed.
#
# Two independent queries are interleaved in the inner loop so that their
# dependent load chains overlap.

        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound,@function
lower_bound:
        # System V AMD64:
        #   %rdi = n, %rsi = sorted, %rdx = q, %rcx = keys, %r8 = idx
        #
        # Callee saved state:
        #   %rbx = n
        #   %rbp = 1 << floor(log2(n))      (initial step value)
        #   %r12 = sorted
        #   %r13 = keys   (running pointer)
        #   %r14 = idx    (running pointer)
        #   %r15 = number of keys left
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              # n
        movq    %rsi, %r12              # sorted
        movq    %rcx, %r13              # keys
        movq    %r8,  %r14              # idx
        movq    %rdx, %r15              # q

        # step0 = 1 << floor(log2(n));  n >= 1 so bsr is well defined
        bsrq    %rbx, %rcx              # rcx = index of highest set bit
        movl    $1, %eax
        shlq    %cl, %rax               # rax = 1 << floor(log2(n))
        movq    %rax, %rbp              # keep it for every query

        cmpq    $2, %r15
        jb      .Llb_tail

        .p2align 4
.Llb_pair:                              # ---- handle two keys at a time ----
        movq    (%r13), %rsi            # key0
        movq    8(%r13), %rdi           # key1
        xorl    %eax, %eax              # d0 = 0
        xorl    %ecx, %ecx              # d1 = 0
        movq    %rbp, %r11              # step

        .p2align 4
.Llb_pstep:
        leaq    (%rax, %r11), %rdx      # m0 = d0 + step
        leaq    (%rcx, %r11), %r8       # m1 = d1 + step
        cmpq    %rbx, %rdx              # m0 - n
        cmovaq  %rbx, %rdx              # m0 = min(m0, n)
        cmpq    %rbx, %r8               # m1 - n
        cmovaq  %rbx, %r8               # m1 = min(m1, n)
        cmpq    %rsi, -8(%r12, %rdx, 8) # sorted[m0-1] - key0
        cmovlq  %rdx, %rax              # d0 = m0 if sorted[m0-1] < key0
        cmpq    %rdi, -8(%r12, %r8, 8)  # sorted[m1-1] - key1
        cmovlq  %r8, %rcx               # d1 = m1 if sorted[m1-1] < key1
        shrq    $1, %r11
        jnz     .Llb_pstep

        movq    %rax, (%r14)            # idx[t] = d0
        movq    %rcx, 8(%r14)           # idx[t+1] = d1
        addq    $16, %r13
        addq    $16, %r14
        subq    $2, %r15
        cmpq    $1, %r15
        ja      .Llb_pair

.Llb_tail:                              # ---- leftover 0 or 1 key(s) ----
        testq   %r15, %r15
        jz      .Llb_done

        .p2align 4
.Llb_single:
        movq    (%r13), %rsi            # key
        xorl    %eax, %eax              # d = 0
        movq    %rbp, %r11              # step

        .p2align 4
.Llb_sstep:
        leaq    (%rax, %r11), %rdx      # m = d + step
        cmpq    %rbx, %rdx              # m - n
        cmovaq  %rbx, %rdx              # m = min(m, n)
        cmpq    %rsi, -8(%r12, %rdx, 8) # sorted[m-1] - key
        cmovlq  %rdx, %rax              # d = m if sorted[m-1] < key
        shrq    $1, %r11
        jnz     .Llb_sstep

        movq    %rax, (%r14)            # idx[t] = d
        addq    $8, %r13
        addq    $8, %r14
        decq    %r15
        jnz     .Llb_single

.Llb_done:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
