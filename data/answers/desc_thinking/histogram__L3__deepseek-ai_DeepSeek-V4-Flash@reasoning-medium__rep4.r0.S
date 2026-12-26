.text
.globl histogram
histogram:
    # Save no callee-saved registers; we only use caller-saved registers.
    # Move arguments to caller-saved registers so we can freely clobber the originals.
    movq %rdi, %r8      # n
    movq %rsi, %r9      # data
    movq %rdx, %r10     # nbins
    movq %rcx, %r11     # hist

    # Clear direction flag (safe and required for rep stosq)
    cld

    # Zero out the histogram array: hist[0..nbins-1] = 0
    movq %r11, %rdi     # destination = hist
    movq %r10, %rcx     # count = nbins
    xorl %eax, %eax     # value = 0
    rep stosq           # fill nbins * 8 bytes with zeros

    # Iterate over data and count occurrences
    xorl %edx, %edx     # i = 0
.Lloop:
    cmpq %r8, %rdx      # i < n ?
    jge .Ldone
    movq (%r9,%rdx,8), %rax   # rax = data[i]
    incq (%r11,%rax,8)        # hist[data[i]]++
    incq %rdx                 # i++
    jmp .Lloop
.Ldone:
    ret
