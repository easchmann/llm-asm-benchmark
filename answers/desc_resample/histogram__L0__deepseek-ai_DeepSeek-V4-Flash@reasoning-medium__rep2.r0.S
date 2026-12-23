.text
.globl histogram
.type histogram, @function
histogram:
    # Move arguments to registers we can freely use.
    movq %rdi, %r8   # n
    movq %rsi, %r9   # data
    movq %rdx, %r10  # nbins
    movq %rcx, %r11  # hist

    # Zero out hist: store nbins zero 64-bit values.
    movq %r11, %rdi  # destination
    movq %r10, %rcx  # count
    xorl %eax, %eax  # zero
    cld
    rep stosq

    # Increment loop.
    movq %r8, %rcx   # count = n
    testq %rcx, %rcx
    jz .Ldone
.Lloop:
    movq (%r9), %rdx   # load data[i]
    incq (%r11,%rdx,8) # hist[data[i]]++
    addq $8, %r9       # advance data pointer
    decq %rcx
    jnz .Lloop
.Ldone:
    ret
.size histogram, .-histogram
