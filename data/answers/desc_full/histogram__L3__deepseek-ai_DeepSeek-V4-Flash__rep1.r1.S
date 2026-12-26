/* histogram.S - count occurrences of values in data array */

.text
.globl histogram
.type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Zero the histogram array
    xorl %r8d, %r8d               # index i = 0
.Lzero_loop:
    cmpq %rdx, %r8
    jae .Lzero_done
    movq $0, (%rcx,%r8,8)
    incq %r8
    jmp .Lzero_loop
.Lzero_done:

    # Process all elements scalar
    movq %rdi, %r9                # counter = n
    testq %r9, %r9
    jz .Ldone

.Lscalar_loop:
    movq (%rsi), %r10             # load data value
    incl (%rcx,%r10,8)            # hist[value]++
    addq $8, %rsi                 # advance data pointer
    decq %r9
    jnz .Lscalar_loop

.Ldone:
    ret
.size histogram, .-histogram
