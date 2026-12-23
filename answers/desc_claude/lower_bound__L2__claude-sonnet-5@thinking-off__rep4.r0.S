# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# rdi = n
# rsi = sorted
# rdx = q
# rcx = keys
# r8  = idx
#
# For each key, performs a standard binary search for the lower bound
# (first index i such that sorted[i] >= key, or n if none).

.globl lower_bound
.type lower_bound,@function

lower_bound:
    # Save n and sorted pointer in callee-saved regs
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = sorted
    movq    %rdx, %r14      # r14 = q
    movq    %rcx, %r15      # r15 = keys
    # r8 = idx (output), keep as is

    xorq    %rbx, %rbx      # rbx = t (loop counter over keys)

.Lloop_keys:
    cmpq    %r14, %rbx
    jge     .Ldone

    movq    (%r15,%rbx,8), %r9   # r9 = key_t

    xorq    %r10, %r10           # lo = 0
    movq    %r12, %r11           # hi = n

.Lbsearch:
    cmpq    %r11, %r10
    jge     .Lbsearch_done

    movq    %r10, %rax
    movq    %r11, %rdx
    subq    %rax, %rdx           # rdx = hi - lo
    shrq    $1, %rdx             # rdx = (hi - lo) / 2
    addq    %rdx, %rax           # rax = mid = lo + (hi-lo)/2

    movq    (%r13,%rax,8), %rdx  # rdx = sorted[mid]
    cmpq    %r9, %rdx
    jge     .Lgo_left

    # sorted[mid] < key: lo = mid + 1
    leaq    1(%rax), %r10
    jmp     .Lbsearch

.Lgo_left:
    # sorted[mid] >= key: hi = mid
    movq    %rax, %r11
    jmp     .Lbsearch

.Lbsearch_done:
    movq    %r10, (%r8,%rbx,8)   # idx[t] = lo

    incq    %rbx
    jmp     .Lloop_keys

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size lower_bound, .-lower_bound
