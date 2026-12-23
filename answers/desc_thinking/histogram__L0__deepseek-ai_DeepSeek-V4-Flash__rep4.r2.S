    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    
    # Save hist base pointer in r8
    movq %rcx, %r8

    # Zero the histogram
    xorl %eax, %eax
    testq %rdx, %rdx
    jle .Lzero_done           # if nbins <= 0, skip (but nbins >= 1 per spec)

    # Vectorized zeroing for nbins >= 4
    movq %rdx, %r9
    shrq $2, %r9              # r9 = nbins / 4
    je .Lzero_scalar
    vpxor %ymm0, %ymm0, %ymm0
.Lzero_vec:
    vmovdqu %ymm0, (%r8)
    addq $32, %r8
    decq %r9
    jnz .Lzero_vec
    movq %rdx, %r9
    andq $-4, %r9             # r9 = nbins & ~3
    subq %r9, %rdx            # remaining scalar count
    # rdx is now the remainder count
.Lzero_scalar:
    testq %rdx, %rdx
    je .Lzero_done
.Lzero_loop:
    movq $0, (%r8)
    addq $8, %r8
    decq %rdx
    jnz .Lzero_loop
.Lzero_done:
    # Restore hist base pointer in r8
    movq %rcx, %r8

    # Process data
    xorl %r9d, %r9d           # i = 0
    testq %rdi, %rdi
    je .Ldone

    # Vectorized gather for 8 elements at a time
    movq %rdi, %r10
    subq $8, %r10
    jle .Lloop_scalar         # if n <= 8 use scalar path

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
    jl .Lloop_vec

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
