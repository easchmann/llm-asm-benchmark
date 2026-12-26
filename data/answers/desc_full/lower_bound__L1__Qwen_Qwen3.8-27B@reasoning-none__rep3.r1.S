    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = sorted
    movq    %rdx, %r13      # r13 = q
    movq    %rcx, %r14      # r14 = keys
    movq    %r8,  %r15      # r15 = idx

    xorq    %r9, %r9        # r9 = t (outer loop counter)

.Louter:
    cmpq    %r9, %r13
    jge     .Ldone

    # Load target = keys[t]
    movq    (%r14,%r9,8), %rax   # rax = target

    # Binary search: lo=0, hi=n
    xorq    %r10, %r10   # r10 = lo = 0
    movq    %rbx, %r11   # r11 = hi = n

.Lbin:
    cmpq    %r10, %r11
    jge     .Lbin_done
    # mid = (lo + hi) / 2
    leaq    (%r10,%r11), %rdx    # rdx = lo + hi
    shrq    $1, %rdx             # rdx = mid

    # Compare sorted[mid] with target
    movq    (%r12,%rdx,8), %rcx  # rcx = sorted[mid]
    cmpq    %rax, %rcx           # compare sorted[mid] with target
    jge     .Lgo_left            # if sorted[mid] >= target, go left

    # sorted[mid] < target, lo = mid + 1
    leaq    1(%rdx), %r10
    jmp     .Lbin

.Lgo_left:
    # sorted[mid] >= target, hi = mid
    movq    %rdx, %r11
    jmp     .Lbin

.Lbin_done:
    # answer = r10 (lo)
    movq    %r10, (%r15,%r9,8)
    incq    %r9
    jmp     .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size lower_bound, .-lower_bound
