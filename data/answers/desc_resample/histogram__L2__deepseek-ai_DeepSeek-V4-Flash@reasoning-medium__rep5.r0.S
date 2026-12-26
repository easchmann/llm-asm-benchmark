    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Preserve arguments in caller-saved registers
    movq %rdi, %r8       # r8 = n
    movq %rsi, %r9       # r9 = data
    movq %rdx, %r10      # r10 = nbins
    movq %rcx, %r11      # r11 = hist

    # Zero out the histogram array
    xorl %eax, %eax
    movq %r11, %rdi
    movq %r10, %rcx
    rep stosq

    # Initialize loop counter and data pointer
    movq %r9, %rsi       # rsi = data pointer
    movq %r8, %rcx       # rcx = n
    testq %rcx, %rcx
    jz .Ldone

.Lloop:
    movq (%rsi), %rax    # Load data[i]
    incq (%r11,%rax,8)   # Increment hist[data[i]]
    addq $8, %rsi        # Advance data pointer
    decq %rcx            # Decrement counter
    jnz .Lloop

.Ldone:
    ret

.size histogram, .-histogram
