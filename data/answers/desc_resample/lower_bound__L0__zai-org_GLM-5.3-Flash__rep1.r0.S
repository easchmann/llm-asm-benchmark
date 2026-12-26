# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# GNU assembler, AT&T syntax, System V AMD64 ABI
#
# Args: n    = %rdi
#       sorted = %rsi
#       q    = %rdx
#       keys = %rcx
#       idx  = %r8
#
# Scratch (caller-saved): %r9 = t, %r10 = lo, %r11 = hi, %rax = mid,
#                         %r12 = key, %r13 = sorted[mid]
# %r12/%r13 are callee-saved, so save them.

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    pushq   %r12
    pushq   %r13

    xorl    %r9d, %r9d              # t = 0
    testq   %rdx, %rdx
    je      .Ldone

.Louter:
    movq    (%rcx,%r9,8), %r12      # key = keys[t]
    xorl    %r10d, %r10d            # lo = 0
    movq    %rdi, %r11              # hi = n

.Linner:
    cmpq    %r11, %r10              # lo vs hi
    jae     .Lstore                 # while (lo < hi)

    movq    %r11, %rax
    subq    %r10, %rax              # hi - lo  (>= 0)
    shrq    $1, %rax                # (hi - lo) / 2
    addq    %r10, %rax              # mid = lo + (hi - lo) / 2

    movq    (%rsi,%rax,8), %r13     # sorted[mid]
    cmpq    %r12, %r13              # sorted[mid] - key
    jl      .Lless                  # if (sorted[mid] < key)

    movq    %rax, %r11              # else hi = mid
    jmp     .Linner

.Lless:
    leaq    1(%rax), %r10           # lo = mid + 1
    jmp     .Linner

.Lstore:
    movq    %r10, (%r8,%r9,8)       # idx[t] = lo
    incq    %r9
    cmpq    %rdx, %r9
    jb      .Louter                 # t < q

.Ldone:
    popq    %r13
    popq    %r12
    ret

    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
