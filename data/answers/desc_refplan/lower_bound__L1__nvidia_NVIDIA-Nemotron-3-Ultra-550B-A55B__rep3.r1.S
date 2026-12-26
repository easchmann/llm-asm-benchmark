    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    pushq %rbx                    # Save callee-saved register for temporary value
    testq %rdx, %rdx              # q == 0? (spec says q>=1, but safe)
    jz .Lreturn

.Louter_loop:
    movq (%rcx), %r10             # Load current key
    xorq %r11, %r11               # lo = 0
    movq %rdi, %rax               # hi = n

.Linner_loop:
    cmpq %r11, %rax               # Compare hi (rax) and lo (r11)
    jle .Linner_done              # If hi <= lo (i.e., lo >= hi), search finished

    movq %r11, %r9                # mid = lo
    addq %rax, %r9                # mid += hi
    shrq $1, %r9                  # mid >>= 1 (unsigned average)

    movq (%rsi,%r9,8), %rbx       # val = sorted[mid]
    cmpq %r10, %rbx               # Compare val (rbx) with key (r10): rbx - r10
    jl .Lless                     # If val < key (signed), go to .Lless

.Lnot_less:                       # val >= key
    movq %r9, %rax                # hi = mid
    jmp .Linner_loop

.Lless:                           # val < key
    leaq 1(%r9), %r11             # lo = mid + 1
    jmp .Linner_loop

.Linner_done:
    movq %r11, (%r8)              # Store result (lo) to idx[t]
    addq $8, %rcx                 # Advance keys pointer
    addq $8, %r8                  # Advance idx pointer
    decq %rdx                     # Decrement remaining query count
    jnz .Louter_loop              # Loop if more queries

.Lreturn:
    popq %rbx                     # Restore rbx
    ret
.size lower_bound, .-lower_bound
