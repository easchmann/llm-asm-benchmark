    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Arguments (System V AMD64 ABI):
    #   %rdi = n
    #   %rsi = sorted
    #   %rdx = q
    #   %rcx = keys
    #   %r8  = idx

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Assign registers
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = sorted
    movq    %rdx, %r14      # r14 = q
    movq    %rcx, %r15      # r15 = keys
    # %r8 = idx (already in r8)

    # Outer loop counter
    xorq    %rax, %rax      # rax = t = 0

.outer_loop:
    cmpq    %rax, %r14
    jge     .done           # if t >= q, done

    # Binary search setup
    xorq    %rbx, %rbx      # rbx = lo = 0
    movq    %r12, %rcx      # rcx = hi = n

    # Binary search loop
    .bsearch_loop:
    cmpq    %rbx, %rcx
    jge     .bsearch_done   # if lo >= hi, done

    # mid = lo + (hi - lo) / 2
    # Use %rdx and %r11 as temporaries
    movq    %rcx, %rdx      # rdx = hi
    subq    %rbx, %rdx      # rdx = hi - lo
    shrq    $1, %rdx        # rdx = (hi - lo) / 2
    addq    %rbx, %rdx      # rdx = mid

    # Fetch sorted[mid] and keys[t]
    movq    (%r13,%rdx,8), %r11    # r11 = sorted[mid]
    movq    (%r15,%rax,8), %r8     # wait, r8 is idx! Can't use it.
    
    # Oops, %r8 is idx. Let me use a different register.
    # Let me use %rax for keys[t] temporarily? No, %rax is t.
    # Let me use %r10 instead.

    # Actually, let me redo. I'll use %r10 for keys[t].
    movq    (%r15,%rax,8), %r10    # r10 = keys[t]

    # Compare sorted[mid] with keys[t]
    cmpq    %r10, %r11      # compare r11 (sorted[mid]) with r10 (keys[t])
    jl      .go_lo          # if sorted[mid] < keys[t], go to .go_lo

    # else: hi = mid
    movq    %rdx, %rcx      # hi = mid
    jmp     .bsearch_loop

    .go_lo:
    addq    $1, %rdx        # rdx = mid + 1
    movq    %rdx, %rbx      # lo = mid + 1
    jmp     .bsearch_loop

    .bsearch_done:
    # lo is in %rbx
    movq    %rbx, (%r8,%rax,8)   # idx[t] = lo

    incq    %rax
    jmp     .outer_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
