/* histogram.s - histogram implementation */
.file "histogram.s"
.text
.globl histogram
.type histogram, @function

histogram:
    # Save arguments to caller-saved registers (no need to push)
    mov    %rdi, %r8            # r8 = n
    mov    %rsi, %r9            # r9 = data
    mov    %rdx, %r10           # r10 = nbins
    mov    %rcx, %r11           # r11 = hist

    # Clear the histogram array using rep stosq
    cld                         # ensure direction flag clear (increment)
    xor    %eax, %eax           # value to store: 0
    mov    %r10, %rcx           # count = nbins
    mov    %r11, %rdi           # destination = hist
    rep stosq                   # store 0 to hist[0 .. nbins-1]

    # Reset pointer to hist for increment phase
    mov    %r11, %rdi           # rdi = hist (base)

    # If n == 0, we are done (though n >= 1 per spec)
    test   %r8, %r8
    jz     .Ldone

    # Initialize i = 0
    xor    %edx, %edx           # rdx = i (use 32-bit to clear upper)

.Lloop:
    # Load data[i]
    mov    (%r9,%rdx,8), %rax   # rax = data[i]
    # Increment hist[data[i]]
    incq   (%rdi,%rax,8)        # hist[data[i]]++
    # Increment i, compare with n
    inc    %rdx
    cmp    %r8, %rdx
    jl     .Lloop

.Ldone:
    ret
.size histogram, .-histogram
.section .note.GNU-stack,"",@progbits
