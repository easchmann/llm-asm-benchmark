# prefix_sum(long n, const long *a, long *out)
#
# System V x86-64 calling convention:
#   %rdi = n
#   %rsi = a
#   %rdx = out
#
# Computes: out[i] = a[0] + a[1] + ... + a[i]

    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Save the input pointers and count
    # %rsi = a
    # %rdx = out
    # %rdi = n

    # Move pointers to working registers (caller-saved, safe to clobber)
    # We'll use:
    #   %rsi: pointer to current element in a
    #   %rdx: pointer to current element in out
    #   %rcx: loop counter (remaining elements)
    #   %rax: running sum
    #   %r8:  temporary for loading

    mov     %rdi, %rcx        # loop counter = n
    mov     $0, %rax          # running sum = 0

    # If n == 0, we're done (though spec says n >= 1)
    .Lprefix_loop:
    test    %rcx, %rcx
    je      .Lprefix_done

    # Load a[i]
    movq    (%rsi), %r8
    # Add to running sum
    addq    %r8, %rax
    # Store running sum to out[i]
    movq    %rax, (%rdx)

    # Advance pointers
    addq    $8, %rsi
    addq    $8, %rdx
    # Decrement counter
    decq    %rcx

    jmp     .Lprefix_loop

.Lprefix_done:
    ret

    .size prefix_sum, .-prefix_sum
