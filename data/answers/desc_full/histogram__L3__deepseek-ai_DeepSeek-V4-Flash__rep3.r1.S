    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Zero out hist array
    xorl %eax, %eax
    movq %rcx, %r8            # save hist base
    movq %rdx, %r9            # save nbins
    leaq (%rcx,%rdx,8), %r10  # end pointer = hist + nbins*8

.Lzero:
    cmpq %r10, %rcx
    jae .Lzero_done
    movq %rax, (%rcx)
    addq $8, %rcx
    jmp .Lzero

.Lzero_done:
    movq %r8, %rcx            # restore hist base

    # Now process data
    movq %rdi, %rax           # n
    testq %rax, %rax
    jz .Ldone

    # Scalar loop for simplicity and correctness
.Lloop:
    movq (%rsi), %r8          # value
    incq (%rcx,%r8,8)
    addq $8, %rsi
    decq %rax
    jnz .Lloop

.Ldone:
    ret

    .size histogram, .-histogram
