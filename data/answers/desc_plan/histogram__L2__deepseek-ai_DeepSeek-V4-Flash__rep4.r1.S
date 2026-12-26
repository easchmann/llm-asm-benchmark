.globl histogram
histogram:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rdx, %rbx          # rbx = nbins (callee-saved)
    movq %rcx, %r12          # r12 = hist base (callee-saved)
    movq %rsi, %r13          # r13 = data pointer (callee-saved)
    movq %rdi, %r14          # r14 = n (callee-saved)

    # Zero histogram
    movq %rbx, %rax
    shrq $2, %rax            # rax = nbins / 4
    movq %r12, %rdx          # rdx = current hist pointer
    testq %rax, %rax
    jz .Lzero_rem
    vpxor %ymm0, %ymm0, %ymm0
.Lzero_vec:
    vmovdqu %ymm0, (%rdx)
    addq $32, %rdx
    decq %rax
    jnz .Lzero_vec
.Lzero_rem:
    movq %rbx, %rax
    andq $3, %rax            # rax = nbins % 4
    testq %rax, %rax
    jz .Lzero_done
.Lzero_scalar:
    movq $0, (%rdx)
    addq $8, %rdx
    decq %rax
    jnz .Lzero_scalar
.Lzero_done:

    # Main loop over data
    movq %r14, %rcx          # rcx = n (loop counter)
    testq %rcx, %rcx
    jz .Ldone
    movq %r13, %rsi          # rsi = data pointer
    movq %r12, %rax          # rax = hist base

.Ldata_loop:
    movq (%rsi), %r9         # r9 = *data
    incq (%rax, %r9, 8)      # hist[value]++
    addq $8, %rsi            # advance data pointer
    decq %rcx
    jnz .Ldata_loop

.Ldone:
    vzeroupper               # avoid AVX transition penalty
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
