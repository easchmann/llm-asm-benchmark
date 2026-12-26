    .text
    .globl histogram
histogram:
    # Save arguments in caller-saved registers
    movq %rdi, %r8          # r8  = n
    movq %rsi, %r9          # r9  = data
    movq %rdx, %r10         # r10 = nbins
    movq %rcx, %r11         # r11 = hist

    # Zero out the histogram array (nbins longs)
    movq %r11, %rdi         # destination = hist
    movq %r10, %rcx         # count = nbins
    xorl %eax, %eax         # value = 0
    rep stosq               # write 0 to nbins 8-byte slots

    # Count occurrences
    xorl %ecx, %ecx         # i = 0
    testq %r8, %r8
    jz .Ldone               # if n == 0, finish

.Lloop:
    movq (%r9,%rcx,8), %rdx # load data[i]
    incq (%r11,%rdx,8)      # increment hist[data[i]]
    incq %rcx               # i++
    cmpq %r8, %rcx          # compare with n
    jl .Lloop

.Ldone:
    ret
