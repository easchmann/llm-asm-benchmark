    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    
    # Save original pointers
    movq %rcx, %r8          # r8 = hist base
    movq %rdx, %r9          # r9 = nbins

    # Zero the histogram
    xorl %eax, %eax
    testq %r9, %r9
    jle .Lzero_done

    # Vectorized zeroing
    movq %r9, %r10
    shrq $2, %r10           # r10 = nbins / 4 (number of 4-element groups)
    vpxor %ymm0, %ymm0, %ymm0
.Lzero_vec:
    vmovdqu %ymm0, (%r8)
    addq $32, %r8
    decq %r10
    jnz .Lzero_vec

    # Scalar remainder
    movq %r9, %r10
    andq $3, %r10           # r10 = nbins % 4
.Lzero_scalar:
    testq %r10, %r10
    je .Lzero_done
    movq $0, (%r8)
    addq $8, %r8
    decq %r10
    jnz .Lzero_scalar

.Lzero_done:
    # Restore hist base pointer
    movq %rcx, %r8

    # Process data
    xorl %r9d, %r9d         # i = 0
    testq %rdi, %rdi
    je .Ldone

    # Vectorized processing for 8 elements at a time
    movq %rdi, %r10
    subq $8, %r10           # r10 = n - 8
    jle .Lloop_scalar       # if n <= 8 use scalar path

.Lloop_vec:
    # Load 8 data elements
    vmovdqu (%rsi,%r9,8), %ymm3

    # Process each element scalar within the vector
    vmovq %xmm3, %rax
    addq $1, (%r8, %rax, 8)

    vpsrldq $8, %ymm3, %ymm4
    vmovq %xmm4, %rax
    addq $1, (%r8, %rax, 8)

    vpsrldq $16, %ymm3, %ymm4
    vmovq %xmm4, %rax
    addq $1, (%r8, %rax, 8)

    vpsrldq $24, %ymm3, %ymm4
    vmovq %xmm4, %rax
    addq $1, (%r8, %rax, 8)

    vextracti128 $1, %ymm3, %xmm4

    vmovq %xmm4, %rax
    addq $1, (%r8, %rax, 8)

    vpsrldq $8, %xmm4, %xmm5
    vmovq %xmm5, %rax
    addq $1, (%r8, %rax, 8)

    vpsrldq $16, %xmm4, %xmm5
    vmovq %xmm5, %rax
    addq $1, (%r8, %rax, 8)

    vpsrldq $24, %xmm4, %xmm5
    vmovq %xmm5, %rax
    addq $1, (%r8, %rax, 8)

    addq $8, %r9
    cmpq %r10, %r9
    jle .Lloop_vec          # process while i <= n-8

.Lloop_scalar:
    cmpq %rdi, %r9
    jge .Ldone
.Lloop:
    movq (%rsi,%r9,8), %rax
    addq $1, (%r8, %rax, 8)
    incq %r9
    cmpq %rdi, %r9
    jl .Lloop

.Ldone:
    ret
    .size histogram, .-histogram
