# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
#   idx[t] = min { i in [0,n] : i == n || sorted[i] >= keys[t] }   (0 <= t < q)
#
# Algorithm
# ---------
# For every key a binary search over the interval [lo,hi] is run:
#
#       mid = (lo + hi) >> 1
#       if (sorted[mid] < KEY)  lo = mid + 1     ; result >  mid
#       else                    hi = mid         ; result <= mid
#
# hi starts at n-1 (NOT n): therefore every load is guaranteed to use an index
# in [0,n-1].  When the true result is n the last update simply sets lo = mid+1
# past hi, and that state is stable for the remaining iterations, so no
# out-of-bounds access can ever occur.
#
# The interval length shrinks as L -> floor(L/2), hence exactly
# k = floor(log2(n)) + 1 iterations are enough (and necessary) to walk the
# interval down to zero, so k can be computed once with BSR and reused for all
# keys.  All data updates use cmov, so the body contains no data-dependent
# branches at all.
#
# Three keys are processed simultaneously (chain 0/1/2 below); the three
# searches are independent, so the out-of-order core overlaps their
# load -> compare chains and the whole batch costs about as much as a single
# search instead of three.
#
# Register use (System V): rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
#   %rbp  = n - 1        %r15 = iteration count
#   chain 0: lo=%rbx hi=%r10    key at (%rcx)
#   chain 1: lo=%r11 hi=%r12    key at 8(%rcx)
#   chain 2: lo=%r13 hi=%r14    key at 16(%rcx)
#   scratch: %rax (mid), %r9 (loaded value)

        .text
        .globl  lower_bound
        .type   lower_bound, @function

lower_bound:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
        bsrq    %rdi, %r15          # r15 = floor(log2(n))   (n >= 1)
        incq    %r15                # r15 = k = number of iterations
        decq    %rdi
        movq    %rdi, %rbp          # rbp = n - 1 = initial "hi"

        cmpq    $3, %rdx
        jb      .Ltail_check

        .p2align 4
.Lbatch:
        xorq    %rbx, %rbx          # lo0 = 0
        movq    %rbp, %r10          # hi0 = n - 1
        xorq    %r11, %r11          # lo1 = 0
        movq    %rbp, %r12          # hi1 = n - 1
        xorq    %r13, %r13          # lo2 = 0
        movq    %rbp, %r14          # hi2 = n - 1
        movq    %r15, %rdi          # loop counter

        .p2align 4
.Lbatch_bit:
        # ---- chain 0 -------------------------------------------------
        leaq    (%rbx,%r10), %rax   # mid0 = (lo0 + hi0) >> 1
        shrq    $1, %rax
        movq    (%rsi,%rax,8), %r9  # v0 = sorted[mid0]
        cmpq    (%rcx), %r9         # compare against key0 (signed)
        cmovge  %rax, %r10          # v0 >= key0 : hi0 = mid0
        leaq    1(%rax), %rax       # mid0 + 1   (lea preserves flags)
        cmovl   %rax, %rbx          # v0 <  key0 : lo0 = mid0 + 1

        # ---- chain 1 -------------------------------------------------
        leaq    (%r11,%r12), %rax
        shrq    $1, %rax
        movq    (%rsi,%rax,8), %r9
        cmpq    8(%rcx), %r9
        cmovge  %rax, %r12
        leaq    1(%rax), %rax
        cmovl   %rax, %r11

        # ---- chain 2 -------------------------------------------------
        leaq    (%r13,%r14), %rax
        shrq    $1, %rax
        movq    (%rsi,%rax,8), %r9
        cmpq    16(%rcx), %r9
        cmovge  %rax, %r14
        leaq    1(%rax), %rax
        cmovl   %rax, %r13

        decq    %rdi
        jnz     .Lbatch_bit

        movq    %rbx, (%r8)
        movq    %r11, 8(%r8)
        movq    %r13, 16(%r8)
        addq    $24, %rcx
        addq    $24, %r8
        subq    $3, %rdx
        cmpq    $3, %rdx
        jae     .Lbatch

.Ltail_check:
        testq   %rdx, %rdx
        jz      .Ldone

        .p2align 4
.Ltail:                                 # remaining keys, one at a time
        xorq    %rbx, %rbx
        movq    %rbp, %r10
        movq    %r15, %rdi
.Ltail_bit:
        leaq    (%rbx,%r10), %rax
        shrq    $1, %rax
        movq    (%rsi,%rax,8), %r9
        cmpq    (%rcx), %r9
        cmovge  %rax, %r10
        leaq    1(%rax), %rax
        cmovl   %rax, %rbx
        decq    %rdi
        jnz     .Ltail_bit

        movq    %rbx, (%r8)
        addq    $8, %rcx
        addq    $8, %r8
        decq    %rdx
        jnz     .Ltail

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
