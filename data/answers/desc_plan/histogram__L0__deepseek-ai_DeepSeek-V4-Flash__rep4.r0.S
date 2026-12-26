.globl histogram
.type histogram, @function
histogram:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # n
    movq %rsi, %r13          # data
    movq %rdx, %r14          # nbins
    movq %rcx, %r15          # hist base

    # ---------- Zero out hist ----------
    movq %r14, %rax
    xorl %ebx, %ebx          # rbx = 0 (index)

    # Vector zeroing: 4 longs at a time
    movq %rax, %rcx
    shrq $2, %rcx            # number of 4-element chunks
    jz   .Lzero_scalar

    vpxor %ymm0, %ymm0, %ymm0
.Lzero_vec:
    vmovdqu %ymm0, (%r15,%rbx,8)
    addq $4, %rbx
    decq %rcx
    jnz  .Lzero_vec

.Lzero_scalar:
    movq %rax, %rcx
    andq $3, %rcx            # remainder
    jz   .Lzero_done
.Lzero_scalar_loop:
    movq $0, (%r15,%rbx,8)
    incq %rbx
    decq %rcx
    jnz  .Lzero_scalar_loop

.Lzero_done:

    # ---------- Accumulate ----------
    xorl %r10d, %r10d        # i = 0
    movq %r12, %rcx          # loop counter = n
    testq %rcx, %rcx
    jz   .Lacc_done

.Lacc_loop:
    movq (%r13,%r10,8), %rax # val = data[i]
    incq (%r15,%rax,8)       # hist[val]++
    incq %r10
    decq %rcx
    jnz  .Lacc_loop

.Lacc_done:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size histogram, .-histogram
