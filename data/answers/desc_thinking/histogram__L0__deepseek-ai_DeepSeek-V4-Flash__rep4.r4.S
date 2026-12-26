    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Save hist base
    movq %rcx, %r8          # r8 = hist base

    # Zero the histogram
    xorl %eax, %eax
    testq %rdx, %rdx
    jle .Lzero_done

    # Vec zeroing (4 longs at a time)
    movq %rdx, %r10
    shrq $2, %r10           # r10 = nbins / 4
    vpxor %ymm0, %ymm0, %ymm0
.Lzero_vec:
    vmovdqu %ymm0, (%r8)
    addq $32, %r8
    decq %r10
    jnz .Lzero_vec

    # Scalar remainder
    movq %rdx, %r10
    andq $3, %r10           # r10 = nbins % 4
.Lzero_scalar:
    testq %r10, %r10
    je .Lzero_done
    movq $0, (%r8)
    addq $8, %r8
    decq %r10
    jmp .Lzero_scalar

.Lzero_done:
    # Restore hist base
    movq %rcx, %r8

    # Process data
    xorl %r9d, %r9d         # i = 0
    testq %rdi, %rdi
    je .Ldone

    # Vectorized for 8 elements at a time
    movq %rdi, %r10
    subq $8, %r10           # r10 = n - 8
    jle .Lloop_scalar       # if n <= 8 go scalar

.Lloop_vec:
    vmovdqu (%rsi,%r9,8), %ymm3

    # Element 0
    vmovq %xmm3, %rax
    addq $1, (%r8,%rax,8)

    # Element 1
    vpsrldq $8, %ymm3, %ymm4
    vmovq %xmm4, %rax
    addq $1, (%r8,%rax,8)

    # Element 2
    vpsrldq $16, %ymm3, %ymm4
    vmovq %xmm4, %rax
    addq $1, (%r8,%rax,8)

    # Element 3
    vpsrldq $24, %ymm3, %ymm4
    vmovq %xmm4, %rax
    addq $1, (%r8,%rax,8)

    vextracti128 $1, %ymm3, %xmm4

    # Element 4
    vmovq %xmm4, %rax
    addq $1, (%r8,%rax,8)

    # Element 5
    vpsrldq $8, %xmm4, %xmm5
    vmovq %xmm5, %rax
    addq $1, (%r8,%rax,8)

    # Element 6
    vpsrldq $16, %xmm4, %xmm5
    vmovq %xmm5, %rax
    addq $1, (%r8,%rax,8)

    # Element 7
    vpsrldq $24, %xmm4, %xmm5
    vmovq %xmm5, %rax
    addq $1, (%r8,%rax,8)

    addq $8, %r9
    cmpq %r10, %r9
    jl .Lloop_vec           # while i < n-8

.Lloop_scalar:
    cmpq %rdi, %r9
    jge .Ldone
.Lloop:
    movq (%rsi,%r9,8), %rax
    addq $1, (%r8,%rax,8)
    incq %r9
    cmpq %rdi, %r9
    jl .Lloop

.Ldone:
    ret
    .size histogram, .-histogram
