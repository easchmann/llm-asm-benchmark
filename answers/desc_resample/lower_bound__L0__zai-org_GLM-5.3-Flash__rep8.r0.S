# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# Convention: System V AMD64 (Linux)
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
# For each key, standard binary search over sorted[0..n) for the first
# position whose element is >= key (lower bound).

    .text
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    # if (q == 0) done -- (guaranteed q >= 1, but handle gracefully)
    testq   %rdx, %rdx
    je      .Ldone

.Louter_loop:
    xorl    %r10d, %r10d            # lo = 0
    movq    %rdi, %r11              # hi = n
    movq    (%rcx), %r9             # key = keys[t]

.Linner_loop:
    cmpq    %r10, %r11              # lo == hi ?
    je      .Lstore

    movq    %r11, %rax              # rax = hi
    subq    %r10, %rax              # rax = hi - lo
    shrq    $1, %rax                # rax = (hi - lo) / 2
    addq    %r10, %rax              # rax = mid = lo + (hi - lo) / 2

    cmpq    %r9, (%rsi,%rax,8)      # compare sorted[mid] with key
    jge     .Lset_hi                # sorted[mid] >= key  -> hi = mid
    leaq    1(%rax), %r10           # sorted[mid] <  key  -> lo = mid + 1
    jmp     .Linner_loop

.Lset_hi:
    movq    %rax, %r11              # hi = mid
    jmp     .Linner_loop

.Lstore:
    movq    %r10, (%r8)             # idx[t] = lo
    addq    $8, %rcx                # advance keys pointer
    addq    $8, %r8                 # advance idx pointer
    decq    %rdx                    # --t remaining
    jne     .Louter_loop

.Ldone:
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
