        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:

# ============================================================================
# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#
# System V AMD64 ABI:
#   n = %rdi, sorted = %rsi, q = %rdx, keys = %rcx, idx = %r8
#
# For each query t in [0, q):
#   idx[t] = smallest i in 0..n such that i==n or sorted[i] >= keys[t]
#
# Implementation: scalar branchy binary search per query.  lo/hi are kept in
# a half-open interval [lo, hi) and hi starts at n+1 so that "everything is
# less than key" (answer = n) is naturally handled without a special case.
# ============================================================================

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %r15              # r15 = q
        movq    %rcx, %r14              # r14 = keys
        movq    %r8, %r13               # r13 = idx

        xorl    %ebx, %ebx              # t = 0

        .p2align 4
.Ltloop:
        cmpq    %r15, %rbx
        jae     .Ldone

        # Load key for query t
        movq    (%r14,%rbx,8), %r12     # r12 = key

        # Binary search: result will be left in %r11
        xorl    %r10d, %r10d            # lo = 0
        leaq    1(%rdi), %r11           # hi = n+1

        .p2align 4
.Lbsloop:
        cmpq    %r11, %r10
        jae     .Lbsdone
        movq    %r10, %rax
        addq    %r11, %rax
        shrq    %rax                    # mid = (lo+hi)/2
        movq    (%rsi,%rax,8), %rcx     # sorted[mid]
        cmpq    %r12, %rcx
        jge     .Lbs_hi
        leaq    1(%rax), %r10           # lo = mid+1
        jmp     .Lbsloop
.Lbs_hi:
        movq    %rax, %r11              # hi = mid
        jmp     .Lbsloop

.Lbsdone:
        movq    %r11, (%r13,%rbx,8)     # idx[t] = hi

        incq    %rbx                    # t++
        jmp     .Ltloop

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .section .note.GNU-stack, "", @progbits
