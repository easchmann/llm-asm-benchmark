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

    # Handle 8 elements at a time if possible
    movq %rdi, %r9                # n
    shrq $3, %r9                  # number of 8-element blocks
    testq %r9, %r9
    jz .Lscalar_remainder

    # For AVX2, process 8 at a time
.Lvector_loop:
    vmovdqu (%rsi), %ymm0          # load 8 longs
    # For each lane, we need to add 1 to hist[value]
    # We'll do this with scalar stores after extracting values
    vmovdqu %ymm0, -32(%rsp)       # spill to stack (need 32 bytes)
    # Extract 8 elements
    movq -32(%rsp), %r10
    incl (%rcx,%r10,8)
    movq -24(%rsp), %r10
    incl (%rcx,%r10,8)
    movq -16(%rsp), %r10
    incl (%rcx,%r10,8)
    movq -8(%rsp), %r10
    incl (%rcx,%r10,8)
    vpermq $0x4E, %ymm0, %ymm0     # high 128 -> low 128
    vmovdqu %ymm0, -32(%rsp)
    movq -32(%rsp), %r10
    incl (%rcx,%r10,8)
    movq -24(%rsp), %r10
    incl (%rcx,%r10,8)
    movq -16(%rsp), %r10
    incl (%rcx,%r10,8)
    movq -8(%rsp), %r10
    incl (%rcx,%r10,8)

    addq $32, %rsi                 # advance data pointer by 8 longs
    decq %r9
    jnz .Lvector_loop

    # Handle remaining elements scalar
.Lscalar_remainder:
    movq %rdi, %r9
    andq $7, %r9                   # remainder n % 8
    testq %r9, %r9
    jz .Ldone

.Lscalar_loop:
    movq (%rsi), %r10
    incl (%rcx,%r10,8)
    addq $8, %rsi
    decq %r9
    jnz .Lscalar_loop

.Ldone:
    vzeroupper                     # clear upper YMM state
    ret
.size histogram, .-histogram
