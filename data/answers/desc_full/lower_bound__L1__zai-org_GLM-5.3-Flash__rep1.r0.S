# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For each query t in 0..q-1:
#   idx[t] = smallest i in 0..n such that (i == n) or (sorted[i] >= keys[t])
#
# Implementation: classic binary search per query.
#
# SysV AMD64 register usage:
#   rdi = n        (kept)
#   rsi = sorted   (kept)
#   rdx = q        (kept)
#   rcx = keys     (kept)
#   r8  = idx      (kept)
#   rbx = t (query loop counter, callee-saved - pushed/popped)
#   rax = lo
#   r11 = hi
#   r9  = mid
#   r10 = current key

    .text
    .p2align 4
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    push    %rbx
    xor     %ebx, %ebx              # t = 0

.Lquery_loop:
    cmp     %rdx, %rbx              # t vs q
    jae     .Ldone

    mov     (%rcx,%rbx,8), %r10     # key = keys[t]

    xor     %eax, %eax              # lo = 0
    mov     %rdi, %r11              # hi = n

.Lsearch_loop:
    cmp     %r11, %rax              # lo >= hi ?
    jae     .Lfound

    lea     (%rax,%r11), %r9        # r9 = lo + hi
    shr     $1, %r9                 # mid = (lo + hi) / 2

    lea     1(%r9), %r11            # r11 = mid + 1 (candidate new lo)

    cmp     (%rsi,%r9,8), %r10      # key - sorted[mid]
    cmovge  %r11, %rax              # key >= sorted[mid]: lo = mid + 1
    cmovl   %r9,  %r11              # key <  sorted[mid]: hi = mid

    jmp     .Lsearch_loop

.Lfound:
    mov     %rax, (%r8,%rbx,8)      # idx[t] = lo
    inc     %rbx
    jmp     .Lquery_loop

.Ldone:
    pop     %rbx
    ret
    .size   lower_bound, .-lower_bound
