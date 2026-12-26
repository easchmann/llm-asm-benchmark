# x86-64 assembly implementation of lower_bound
# System V calling convention:
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx

    .text
    .globl lower_bound

lower_bound:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = sorted
    movq    %rdx, %r14        # r14 = q (remaining count)
    movq    %rcx, %r15        # r15 = keys pointer
    movq    %r8,  %rbx        # rbx = idx pointer

    cmpq    $0, %r14
    je      .Ldone

.Louter_loop:
    # Load current key
    movq    (%r15), %r10
    addq    $8, %r15          # advance keys pointer

    # Binary search for lower_bound of r10 in sorted[0..r12-1]
    # lo = 0, hi = r12
    movq    $0, %r9           # r9 = lo
    movq    %r12, %r11        # r11 = hi

.Linner_loop:
    cmpq    %r9, %r11
    jge     .Linner_done

    # mid = (lo + hi) / 2
    # We need to compute mid without clobbering r9 and r11 permanently
    # mid = (r9 + r11) >> 1
    movq    %r9, %rax
    addq    %r11, %rax
    sarq    $1, %rax
    # rax = mid

    # Load sorted[mid]
    leaq    (%r13, %rax, 8), %rdx
    movq    (%rdx), %rdx      # rdx = sorted[mid]

    # Compare: if sorted[mid] < key, then lo = mid + 1, else hi = mid
    cmpq    %r10, %rdx
    jge     .Lsorted_ge_key   # if sorted[mid] >= key, go to .Lsorted_ge_key

    # sorted[mid] < key: lo = mid + 1
    addq    $1, %rax
    movq    %rax, %r9
    jmp     .Linner_loop

.Lsorted_ge_key:
    # sorted[mid] >= key: hi = mid
    movq    %rax, %r11
    jmp     .Linner_loop

.Linner_done:
    # r9 = lo = lower_bound index
    movq    %r9, (%rbx)
    addq    $8, %rbx          # advance idx pointer

    # Decrement outer loop counter
    decq    %r14
    jne     .Louter_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    retq
