.text
.globl histogram
.type histogram, @function
histogram:
    # Arguments: rdi = n, rsi = data, rdx = nbins, rcx = hist
    # Save arguments in registers that will survive the zeroing loop.
    movq %rdi, %r8     # r8 = n
    movq %rsi, %r9     # r9 = data
    movq %rdx, %r10    # r10 = nbins
    movq %rcx, %r11    # r11 = hist

    # Zero out hist[0 .. nbins-1] using rep stosq
    movq %r11, %rdi    # rdi = hist
    movq %r10, %rcx    # rcx = nbins
    xorl %eax, %eax    # rax = 0
    cld
    rep stosq          # store zero for each long

    # Loop over the data array, incrementing corresponding histogram buckets
    movq %r8, %rcx     # rcx = n (loop counter)
    movq %r9, %rsi     # rsi = data (current pointer)
.Lloop:
    movq (%rsi), %rax  # load data[i]
    addq $8, %rsi      # move to next element
    incq (%r11,%rax,8) # hist[data[i]]++
    decq %rcx
    jnz .Lloop

    ret
.size histogram, .-histogram
.section .note.GNU-stack,"",@progbits
