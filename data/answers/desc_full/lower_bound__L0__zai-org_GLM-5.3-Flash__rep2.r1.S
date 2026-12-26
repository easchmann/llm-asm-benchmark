# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
# Computes, for each t in [0, q): idx[t] = first index i such that sorted[i] >= keys[t]
# (i.e., lower_bound of keys[t] in sorted), via binary search per query.

    .text
    .globl lower_bound
    .p2align 4
lower_bound:
    pushq   %r12                    # r12 is callee-saved; must preserve it

    xorl    %r9d, %r9d              # t = 0

.Louter:
    cmpq    %rdx, %r9               # t < q ?
    jge     .Ldone

    movq    (%rcx,%r9,8), %r10      # r10 = keys[t]
    xorl    %r11d, %r11d            # lo = 0
    movq    %rdi, %rax              # hi = n

.Linner:
    cmpq    %rax, %r11              # lo < hi ?
    jge     .Lstore

    # mid = lo + (hi - lo) / 2
    movq    %rax, %r12
    subq    %r11, %r12              # r12 = hi - lo
    shrq    $1, %r12                # r12 = (hi - lo) / 2
    addq    %r11, %r12              # r12 = mid

    cmpq    %r10, (%rsi,%r12,8)     # compare sorted[mid] with keys[t]
    jge     .Lhi_mid                # sorted[mid] >= key  -> hi = mid

    leaq    1(%r12), %r11           # sorted[mid] < key   -> lo = mid + 1
    jmp     .Linner

.Lhi_mid:
    movq    %r12, %rax              # hi = mid
    jmp     .Linner

.Lstore:
    movq    %r11, (%r8,%r9,8)       # idx[t] = lo
    incq    %r9
    jmp     .Louter

.Ldone:
    popq    %r12                    # restore callee-saved r12
    ret
