    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r9

    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = sorted
    movq    %rdx, %r13      # r13 = q
    movq    %rcx, %r14      # r14 = keys
    movq    %r8,  %r15      # r15 = idx

    movq    $0, %r9         # r9 = t (outer loop counter)

.Louter:
    cmpq    %r9, %r13
    jge     .Ldone

    # target = keys[r9]
    movq    (%r14,%r9,8), %rax   # rax = target

    # Binary search: lo=0, hi=n, find smallest i in [0,n] with sorted[i] >= target, or n.
    movq    $0, %r10        # r10 = lo
    movq    %rbx, %r11      # r11 = hi

.Lbin:
    cmpq    %r10, %r11
    jge     .Lbin_done
    # mid = (lo + hi) >> 1
    leaq    (%r10,%r11), %rdx
    shrq    $1, %rdx
    # rdx = mid
    # Compare sorted[mid] with target
    movq    (%r12,%rdx,8), %rcx   # rcx = sorted[mid] (note: rcx was keys, but we saved keys in r14)
    cmpq    %rax, %rcx
    jge     .Lgo_left     # if sorted[mid] >= target, go left: hi = mid
.Lgo_right:
    # sorted[mid] < target, lo = mid + 1
    leaq    1(%rdx), %r10
    jmp     .Lbin
.Lgo_left:
    movq    %rdx, %r11
    jmp     .Lbin

.Lbin_done:
    # answer = r10 (lo)
    movq    %r10, (%r15,%r9,8)
    incq    %r9
    jmp     .Louter

.Ldone:
    popq    %r9
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size lower_bound, .-lower_bound
