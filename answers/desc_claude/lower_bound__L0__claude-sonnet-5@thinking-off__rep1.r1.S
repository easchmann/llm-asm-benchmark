# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Standard binary search (lower_bound) per key, no external calls.

    .text
    .globl lower_bound
    .type lower_bound,@function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq   %rdx, %rdx
    jle     .Ldone

    pushq   %r12
    pushq   %r13

    xorq    %r9, %r9          # t = 0

.Lloop_t:
    cmpq    %rdx, %r9
    jge     .Lcleanup

    movq    (%rcx,%r9,8), %r10   # key = keys[t]
    xorq    %r11, %r11           # lo = 0
    movq    %rdi, %rax           # hi = n

.Lloop_bs:
    cmpq    %rax, %r11
    jge     .Lstore

    movq    %rax, %r12
    subq    %r11, %r12           # hi - lo
    sarq    $1, %r12             # (hi - lo) / 2
    addq    %r11, %r12           # mid = lo + (hi-lo)/2

    movq    (%rsi,%r12,8), %r13  # sorted[mid]
    cmpq    %r10, %r13
    jl      .Lgo_right

    # sorted[mid] >= key  -> hi = mid
    movq    %r12, %rax
    jmp     .Lloop_bs

.Lgo_right:
    # sorted[mid] < key -> lo = mid + 1
    leaq    1(%r12), %r11
    jmp     .Lloop_bs

.Lstore:
    movq    %r11, (%r8,%r9,8)    # idx[t] = lo

    incq    %r9
    jmp     .Lloop_t

.Lcleanup:
    popq    %r13
    popq    %r12

.Ldone:
    ret

    .size lower_bound, .-lower_bound
