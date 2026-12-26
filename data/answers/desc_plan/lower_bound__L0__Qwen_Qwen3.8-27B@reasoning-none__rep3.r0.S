# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64 ABI:
#   %rdi = n
#   %rsi = sorted
#   %rdx = q
#   %rcx = keys
#   %r8  = idx

    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Assign registers
    movq    %rdi, %r14      # r14 = n
    movq    %rsi, %rbx      # rbx = sorted pointer
    movq    %rdx, %r15      # r15 = q (outer loop counter)
    movq    %rcx, %r12      # r12 = keys pointer
    movq    %r8,  %r13      # r13 = idx pointer

    # Check if q <= 0 (though problem says q >= 1, be safe)
    cmpq    $0, %r15
    jle     .Ldone

.Louter_loop:
    # Load current key
    movq    (%r12), %r8     # r8 = keys[t]

    # Initialize binary search
    movq    $0, %rax        # rax = lo = 0
    movq    %r14, %rcx      # rcx = hi = n

.Linner_loop:
    # Check lo < hi
    cmpq    %rcx, %rax
    jge     .Linner_done

    # Calculate mid = lo + (hi - lo) / 2
    # mid = (lo + hi) / 2 is also fine since lo < hi and they are non-negative
    # But let's follow the spec exactly: lo + (hi-lo)/2
    movq    %rcx, %rdx
    subq    %rax, %rdx
    sarq    $1, %rdx
    addq    %rax, %rdx      # rdx = mid

    # Load sorted[mid]
    movq    (%rbx, %rdx, 8), %rsi   # rsi = sorted[mid]

    # Compare sorted[mid] < keys[t]
    cmpq    %r8, %rsi
    jl      .Lgo_right

    # sorted[mid] >= keys[t], so hi = mid
    movq    %rdx, %rcx
    jmp     .Linner_loop

.Lgo_right:
    # sorted[mid] < keys[t], so lo = mid + 1
    addq    $1, %rdx
    movq    %rdx, %rax

    jmp     .Linner_loop

.Linner_done:
    # Store result: idx[t] = lo
    movq    %rax, (%r13)

    # Advance pointers and decrement counter
    addq    $8, %r12
    addq    $8, %r13
    decq    %r15

    cmpq    $0, %r15
    jg      .Louter_loop

.Ldone:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
