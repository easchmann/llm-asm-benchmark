    .globl lower_bound
    .text

lower_bound:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx
    #
    # We need to find for each t in [0, q):
    #   idx[t] = lower_bound(sorted, n, keys[t])
    # where lower_bound returns the first index i such that sorted[i] >= key,
    # or n if no such index exists.
    #
    # Strategy: For each key, perform a binary search on the sorted array.
    # We'll loop over q keys, and for each do a binary search over n elements.

    # Save callee-saved registers we'll use
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # r12 = n
    # r13 = sorted
    # r14 = q
    # r15 = keys
    # rbp = idx

    movq %rdi, %r12   # r12 = n
    movq %rsi, %r13   # r13 = sorted
    movq %rdx, %r14   # r14 = q
    movq %rcx, %r15   # r15 = keys
    movq %r8, %rbp    # rbp = idx

    # Loop over each key t from 0 to q-1
    # t is in %rax

    movq $0, %rax     # t = 0

.L_outer_loop:
    cmpq %r14, %rax
    jge .L_done

    # For key t:
    #   key = keys[t]
    #   Perform binary search on sorted[0..n)

    # Load key
    movq (%r15, %rax, 8), %r10   # r10 = keys[t]

    # Binary search: find smallest i in [0, n] such that sorted[i] >= key
    # lo = 0, hi = n
    movq $0, %rcx       # lo = 0 (rcx)
    movq %r12, %rdx     # hi = n (rdx)

    # While lo < hi:
    #   mid = (lo + hi) / 2
    #   if sorted[mid] < key: lo = mid + 1
    #   else: hi = mid

.L_bs_loop:
    cmpq %rdx, %rcx     # lo vs hi
    jge .L_bs_done      # if lo >= hi, exit

    # mid = (lo + hi) >> 1
    lea  (%rcx, %rdx), %r11
    shr  $1, %r11       # r11 = mid = (lo + hi) / 2

    # Load sorted[mid]
    movq (%r13, %r11, 8), %r9  # r9 = sorted[mid]

    # Compare sorted[mid] with key (r10)
    cmpq %r10, %r9
    jl .L_bs_lo         # if sorted[mid] < key, go to update lo

    # sorted[mid] >= key, so hi = mid
    movq %r11, %rdx
    jmp .L_bs_loop

.L_bs_lo:
    # sorted[mid] < key, so lo = mid + 1
    lea  (%r11, $1), %rcx
    jmp .L_bs_loop

.L_bs_done:
    # rax = lo is the answer
    movq %rcx, %rax     # rax = index

    # Store idx[t] = rax
    movq %rax, (%rbp, %rax, 8)

    # Increment t
    incq %rax

    # Check if we've processed all q keys
    cmpq %r14, %rax
    jl .L_outer_loop

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size lower_bound, .-lower_bound
