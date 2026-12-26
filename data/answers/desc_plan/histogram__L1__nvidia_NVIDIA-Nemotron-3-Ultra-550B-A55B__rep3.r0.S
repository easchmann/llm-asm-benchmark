.text
.globl histogram
.type histogram, @function
histogram:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    vxorps %ymm0, %ymm0, %ymm0      # zero vector
    movq %rdx, %r14                 # r14 = nbins
    movq %rcx, %r13                 # r13 = hist base pointer
    movq %r14, %r12
    shrq $2, %r12                   # r12 = nbins / 4 (vector count)
    testq %r12, %r12
    je .Lzero_remainder

.Lzero_vector_loop:
    vmovdqu %ymm0, (%r13)           # store 4 zeros (unaligned)
    addq $32, %r13
    decq %r12
    jne .Lzero_vector_loop

.Lzero_remainder:
    andq $3, %r14                   # r14 = nbins % 4
    testq %r14, %r14
    je .Lzero_done

.Lzero_scalar_loop:
    movq $0, (%r13)
    addq $8, %r13
    decq %r14
    jne .Lzero_scalar_loop

.Lzero_done:
    movq %rcx, %r13                 # reset r13 to hist base
    movq %rdi, %r12                 # r12 = n (loop counter)
    testq %r12, %r12
    je .Lhist_done

.Lhist_loop:
    movq (%rsi), %rax               # load data[i]
    incq (%r13,%rax,8)              # hist[data[i]]++
    addq $8, %rsi
    decq %r12
    jne .Lhist_loop

.Lhist_done:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size histogram, .-histogram
