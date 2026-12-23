.text
.globl lower_bound
.type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V x86-64 calling convention:
#   %rdi = n
#   %rsi = sorted
#   %rdx = q
#   %rcx = keys
#   %r8  = idx

lower_bound:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbp

    movq    %rdi, %r12    # n
    movq    %rsi, %r13    # sorted
    movq    %rdx, %r14    # q
    movq    %rcx, %r15    # keys
    movq    %r8,  %rbp    # idx

    # t = 0
    xorq    %rax, %rax    # t = 0

.Louter_loop:
    cmpq    %rax, %r14
    jge     .Ldone        # if t >= q, done

    # keys[t]
    leaq    (%r15,%rax,8), %rdi   # &keys[t]
    movq    (%rdi), %rsi          # target = keys[t]

    # Binary search: find smallest i in [0, n] such that i == n or sorted[i] >= target
    # lo = 0, hi = n
    xorq    %rcx, %rcx            # lo = 0
    movq    %r12, %rdx            # hi = n

.Lbin_search:
    # while lo < hi:
    cmpq    %rcx, %rdx
    jge     .Lbin_search_done     # if lo >= hi, done

    # mid = lo + (hi - lo) / 2
    movq    %rcx, %r8             # temp = lo
    subq    %rcx, %rdx            # rdx = hi - lo
    shrq    $1, %rdx              # rdx = (hi - lo) / 2
    addq    %r8, %rdx             # rdx = lo + (hi-lo)/2 = mid

    # sorted[mid]
    leaq    (%r13,%rdx,8), %r8    # &sorted[mid]
    movq    (%r8), %r9            # sorted[mid]

    # if sorted[mid] >= target: hi = mid
    # else: lo = mid + 1

    cmpq    %rsi, %r9             # compare target with sorted[mid]
    jge     .Lgo_hi               # if target <= sorted[mid], i.e., sorted[mid] >= target
    # else sorted[mid] < target
    addq    $1, %rdx              # lo = mid + 1
    movq    %rdx, %rcx
    jmp     .Lbin_search

.Lgo_hi:
    movq    %rdx, %rdx            # hi = mid (already in rdx)
    jmp     .Lbin_search

.Lbin_search_done:
    # result = lo = %rcx
    movq    %rcx, (%rbp,%rax,8)   # idx[t] = lo

    incq    %rax
    jmp     .Louter_loop

.Ldone:
    popq    %rbp
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size lower_bound, .-lower_bound
