.globl histogram
histogram:
    pushq %rbx
    pushq %rbp
    movq %rdx, %rbx          # rbx = nbins
    movq %rcx, %rbp          # rbp = hist base
    movq %rsi, %rax          # rax = data pointer

    # Zero histogram
    movq %rbx, %r8           # r8 = nbins
    shrq $2, %r8             # r8 = nbins / 4
    testq %r8, %r8
    jz .Lzero_rem
    vpxor %ymm0, %ymm0, %ymm0
.Lzero_vec:
    vmovdqu %ymm0, (%rbp)
    addq $32, %rbp
    decq %r8
    jnz .Lzero_vec
.Lzero_rem:
    movq %rbx, %r8
    andq $3, %r8             # r8 = nbins % 4
    testq %r8, %r8
    jz .Lzero_done
.Lzero_scalar:
    movq $0, (%rbp)
    addq $8, %rbp
    decq %r8
    jnz .Lzero_scalar
.Lzero_done:

    # Main loop over data
    movq %rax, %rsi          # rsi = data pointer
    movq %rdi, %rcx          # rcx = n (counter)
    testq %rcx, %rcx
    jz .Ldone
    movq %rbp, %rax          # rax = hist base (restored after zeroing)
    subq $8, %rax            # adjust to original base (we advanced during zeroing)
.Ldata_loop:
    movq (%rsi), %r9         # r9 = *data
    incq (%rax, %r9, 8)      # hist[value]++
    addq $8, %rsi
    decq %rcx
    jnz .Ldata_loop

.Ldone:
    popq %rbp
    popq %rbx
    ret
