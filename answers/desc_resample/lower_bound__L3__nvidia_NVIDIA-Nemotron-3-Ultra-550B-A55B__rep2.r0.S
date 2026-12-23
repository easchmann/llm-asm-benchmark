.section .text
.globl lower_bound
.type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# Arguments per System V AMD64 ABI:
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx
lower_bound:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Move arguments to callee-saved registers for the duration of the function
    movq    %rdi, %rbx      # n
    movq    %rsi, %rbp      # sorted
    movq    %rcx, %r12      # keys
    movq    %r8,  %r13      # idx
    movq    %rdx, %r14      # q (loop counter)

    # If q == 0, nothing to do (but problem states q >= 1)
    testq   %r14, %r14
    jz      .Lend

.Louter_loop:
    # Load current key
    movq    (%r12), %r11    # key = keys[i]

    # Binary search for lower bound of key in sorted[0..n-1]
    xorq    %rax, %rax      # low = 0
    movq    %rbx, %rdx      # high = n

.Lbinary_loop:
    cmpq    %rax, %rdx
    jge     .Lbinary_done   # if low >= high, done

    # mid = (low + high) / 2
    movq    %rax, %rcx
    addq    %rdx, %rcx
    shrq    $1, %rcx        # logical shift right (low+high >= 0)

    # mid_val = sorted[mid]
    movq    (%rbp,%rcx,8), %rsi

    # Compare mid_val with key (signed comparison)
    cmpq    %rsi, %r11
    jl      .Lless          # if mid_val < key

    # mid_val >= key: high = mid
    movq    %rcx, %rdx
    jmp     .Lbinary_loop

.Lless:
    # mid_val < key: low = mid + 1
    leaq    1(%rcx), %rax
    jmp     .Lbinary_loop

.Lbinary_done:
    # Store result (low) into idx[i]
    movq    %rax, (%r13)

    # Advance to next key and idx
    addq    $8, %r12
    addq    $8, %r13
    decq    %r14
    jnz     .Louter_loop

.Lend:
    # Restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
