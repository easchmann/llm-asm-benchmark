# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Args:
#   %rdi = n
#   %rsi = sorted
#   %rdx = q
#   %rcx = keys
#   %r8  = idx

    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Copy arguments to callee-saved registers for stability
    movq    %rdi, %r15      # r15 = n
    movq    %rsi, %r12      # r12 = sorted base
    movq    %rcx, %r13      # r13 = keys base
    movq    %r8,  %r14      # r14 = idx base

    # Outer loop: iterate over q keys
    # %rdi = j (index into keys/idx), starts at 0
    # %rdx = q (remaining count / total count)
    movq    $0, %rdi

    .Louter_loop:
    cmpq    %rdx, %rdi
    jge     .Louter_done    # if j >= q, exit outer loop

    # Load current key: key = keys[j]
    movq    (%r13, %rdi, 8), %rbx   # %rbx = key

    # Initialize binary search: low = 0, high = n
    movq    $0, %rsi                  # %rsi = low
    movq    %r15, %rcx                # %rcx = high = n

    .Linner_loop:
    cmpq    %rsi, %rcx
    jge     .Linner_done              # if low >= high, binary search done

    # mid = low + (high - low) / 2
    movq    %rcx, %r8                 # r8 = high
    subq    %rsi, %r8                 # r8 = high - low
    shrq    $1, %r8                   # r8 = (high - low) / 2
    addq    %rsi, %r8                 # r8 = low + (high-low)/2 = mid

    # Load sorted[mid] into %r11
    movq    (%r12, %r8, 8), %r11     # %r11 = sorted[mid]

    # Compare: if sorted[mid] < key, then low = mid + 1
    # else high = mid
    cmpq    %rbx, %r11
    jae     .Lhigh_mid                # if sorted[mid] >= key (i.e., not less), go to high=mid

    # sorted[mid] < key: low = mid + 1
    addq    $1, %r8                   # mid + 1
    movq    %r8, %rsi                 # low = mid + 1
    jmp     .Linner_loop

    .Lhigh_mid:
    movq    %r8, %rcx                 # high = mid
    jmp     .Linner_loop

    .Linner_done:
    # Result is in %rsi (low)
    movq    %rsi, (%r14, %rdi, 8)    # idx[j] = low

    # Increment j
    addq    $1, %rdi
    jmp     .Louter_loop

    .Louter_done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
