.section .text
.globl lower_bound
.type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# RDI = n, RSI = sorted, RDX = q, RCX = keys, R8 = idx
lower_bound:
    pushq   %r12                    # Save callee-saved register

.L_key_loop:
    movq    (%rcx), %r9             # Load current key
    xorq    %r10, %r10              # low = 0
    movq    %rdi, %r11              # high = n

.L_bin_loop:
    cmpq    %r10, %r11              # Compare high - low
    jle     .L_bin_done             # Exit if high <= low (i.e., low >= high)

    movq    %r10, %rax              # mid = low
    addq    %r11, %rax              # mid += high
    shrq    $1, %rax                # mid >>= 1  (mid = (low+high)/2)

    leaq    1(%rax), %r12           # mid+1

    cmpq    %r9, (%rsi,%rax,8)      # Compare sorted[mid] with key
    cmovl   %r12, %r10              # if (sorted[mid] < key)  low = mid+1
    cmovge  %rax, %r11              # else                    high = mid

    jmp     .L_bin_loop

.L_bin_done:
    movq    %r10, (%r8)             # Store result index
    addq    $8, %rcx                # Advance keys pointer
    addq    $8, %r8                 # Advance idx pointer
    decq    %rdx                    # Decrement key counter
    jnz     .L_key_loop             # Process next key if any

    popq    %r12                    # Restore callee-saved register
    ret
