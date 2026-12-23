# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# For each key, binary search in sorted[] for the first element >= key
# (standard lower_bound), store resulting index (0..n) into idx[].

.globl lower_bound
.type lower_bound,@function

lower_bound:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save args into stable registers
    movq    %rdi, %r9          # n
    movq    %rsi, %r10         # sorted
    movq    %rdx, %r11         # q
    movq    %rcx, %r12         # keys
    movq    %r8,  %r13         # idx

    xorq    %r14, %r14         # i = 0 (index into keys/idx)

.Lloop_keys:
    cmpq    %r11, %r14
    jge     .Ldone

    movq    (%r12,%r14,8), %rax   # key = keys[i]

    # binary search: lo = 0, hi = n
    xorq    %rbx, %rbx            # lo = 0
    movq    %r9, %rcx             # hi = n

.Lbsearch:
    cmpq    %rcx, %rbx
    jge     .Lstore

    movq    %rbx, %rdx
    addq    %rcx, %rdx
    shrq    $1, %rdx               # mid = (lo+hi)/2

    movq    (%r10,%rdx,8), %r15   # sorted[mid]
    cmpq    %rax, %r15
    jl      .Llo_up

    # sorted[mid] >= key -> hi = mid
    movq    %rdx, %rcx
    jmp     .Lbsearch

.Llo_up:
    # sorted[mid] < key -> lo = mid + 1
    leaq    1(%rdx), %rbx
    jmp     .Lbsearch

.Lstore:
    movq    %rbx, (%r13,%r14,8)

    incq    %r14
    jmp     .Lloop_keys

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size lower_bound,.-lower_bound
