.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12

    # Register assignment on entry (System V AMD64):
    # %rdi = n
    # %rsi = sorted
    # %rdx = q
    # %rcx = keys
    # %r8  = idx

    # We'll use:
    # %r9  = t (outer loop counter)
    # %r10 = current key
    # %r11 = lo (low bound in binary search)
    # %rcx = hi (high bound in binary search) — reused after saving keys pointer
    # %rax = mid
    # %rbx = sorted[mid] (loaded value)
    # %r12 = keys pointer (saved from %rcx)
    # %rdx = q (unchanged, used for outer loop limit)
    # %rsi = sorted (unchanged)
    # %rdi = n (used only to initialize hi)
    # %r8  = idx (unchanged)

    movq %rcx, %r12       # save keys pointer in callee-saved %r12
    xorq %r9, %r9         # t = 0

outer_loop:
    cmpq %r9, %rdx        # if t >= q, we are done
    jge end_outer

    # Load key = keys[t]
    movq (%r12, %r9, 8), %r10

    # Binary search initialization
    xorq %r11, %r11       # lo = 0
    movq %rdi, %rcx       # hi = n (now %rcx free for hi)

bin_loop:
    cmpq %r11, %rcx       # while (lo < hi)
    jge bin_done

    # mid = lo + (hi - lo) / 2
    movq %rcx, %rax
    subq %r11, %rax
    shrq $1, %rax
    addq %r11, %rax       # %rax = mid

    # Load sorted[mid]
    movq (%rsi, %rax, 8), %rbx

    # Compare sorted[mid] with key
    cmpq %r10, %rbx
    jl less_than          # if sorted[mid] < key

    # else hi = mid
    movq %rax, %rcx
    jmp bin_loop

less_than:
    # lo = mid + 1
    leaq 1(%rax), %r11
    jmp bin_loop

bin_done:
    # Store result idx[t] = lo
    movq %r11, (%r8, %r9, 8)

    incq %r9
    jmp outer_loop

end_outer:
    popq %r12
    popq %rbx
    retq
.size lower_bound, .-lower_bound
