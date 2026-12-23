.globl histogram
.text

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Zero out histogram — nbins ≥ 1
    xorl %eax, %eax
    xorq %r8, %r8            # bin index for scalar loop

    # Vector zero (YMM)
    vpxor %ymm0, %ymm0, %ymm0

    # Zero in chunks of 8 longs (64 bytes)
    movq %rdx, %r9
    shrq $3, %r9             # r9 = nbins / 8
    xorq %r10, %r10
clear_vec:
    cmpq %r9, %r10
    jge clear_remainder
    vmovdqu %ymm0, (%rcx,%r10,8)
    incq %r10
    jmp clear_vec

clear_remainder:
    # Clear remaining 0..7 bins
    movq %rdx, %r11
    andq $7, %r11            # r11 = nbins % 8
    leaq (%rcx,%r9,8), %rax  # start of remainder area
    xorq %r10, %r10
clear_small:
    cmpq %r11, %r10
    jge start_counting
    movq $0, (%rax,%r10,8)
    incq %r10
    jmp clear_small

start_counting:
    # Counting loop
    xorq %r8, %r8            # i = 0
count_loop:
    cmpq %rdi, %r8
    jge done
    movq (%rsi,%r8,8), %r10  # data[i]
    incq (%rcx,%r10,8)       # hist[data[i]]++
    incq %r8
    jmp count_loop

done:
    ret
