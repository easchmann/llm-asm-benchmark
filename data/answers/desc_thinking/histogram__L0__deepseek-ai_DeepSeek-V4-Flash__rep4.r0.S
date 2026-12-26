    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Zero the histogram
    xorl %eax, %eax
    testq %rdx, %rdx
    jle .Lzero_done           # if nbins <= 0, skip (but nbins >= 1 per spec)
    
    # Vectorized zeroing for nbins >= 4
    movq %rdx, %r8
    shrq $2, %r8              # r8 = nbins / 4
    je .Lzero_scalar
    vpxor %ymm0, %ymm0, %ymm0
.Lzero_vec:
    vmovdqu %ymm0, (%rcx)
    addq $32, %rcx
    decl %r8
    jnz .Lzero_vec
    andq $-4, %rdx            # rdx = nbins & ~3
.Lzero_scalar:
    testq %rdx, %rdx
    je .Lzero_done
.Lzero_loop:
    movq $0, (%rcx)
    addq $8, %rcx
    decq %rdx
    jnz .Lzero_loop
.Lzero_done:
    # At this point rcx points past the end of hist
    
    # Process data
    xorl %r9d, %r9d           # i = 0
    testq %rdi, %rdi
    je .Ldone
    
    # Vectorized gather for i+7 < n (8 elements at a time)
    movq %rdi, %r10
    subq $8, %r10
    jle .Lloop_scalar         # if n <= 8 use scalar path

.Lloop_vec:
    vpxor %ymm1, %ymm1, %ymm1
    vpcmpeqd %ymm2, %ymm2, %ymm2
    vpsubq %ymm2, %ymm1, %ymm2  # all ones, will use for mask

    # Load 8 data elements
    vmovdqu (%rsi,%r9,8), %ymm3
    
    # For each of 8 elements, do histogram increment
    # We'll do this scalar per-element since gather is complex
    # Use vector increments with broadcast and compare
    
    # Process element 0
    vmovq %xmm3, %rax
    addq $1, (%rcx, %rax, 8)  # hist[data[i]]++
    
    # Shift right by 64 bits and get element 1
    vpsrldq $8, %ymm3, %ymm4
    vmovq %xmm4, %rax
    addq $1, (%rcx, %rax, 8)
    
    # Element 2
    vpsrldq $16, %ymm3, %ymm4
    vmovq %xmm4, %rax
    addq $1, (%rcx, %rax, 8)
    
    # Element 3
    vpsrldq $24, %ymm3, %ymm4
    vmovq %xmm4, %rax
    addq $1, (%rcx, %rax, 8)
    
    # Use vextracti128 for upper 128 bits
    vextracti128 $1, %ymm3, %xmm4
    
    # Element 4
    vmovq %xmm4, %rax
    addq $1, (%rcx, %rax, 8)
    
    # Element 5
    vpsrldq $8, %xmm4, %xmm5
    vmovq %xmm5, %rax
    addq $1, (%rcx, %rax, 8)
    
    # Element 6
    vpsrldq $16, %xmm4, %xmm5
    vmovq %xmm5, %rax
    addq $1, (%rcx, %rax, 8)
    
    # Element 7
    vpsrldq $24, %xmm4, %xmm5
    vmovq %xmm5, %rax
    addq $1, (%rcx, %rax, 8)
    
    addq $8, %r9
    cmpq %r10, %r9
    jl .Lloop_vec

.Lloop_scalar:
    cmpq %rdi, %r9
    jge .Ldone
.Lloop:
    movq (%rsi,%r9,8), %rax
    addq $1, (%rcx, %rax, 8)
    incq %r9
    cmpq %rdi, %r9
    jl .Lloop

.Ldone:
    ret
    .size histogram, .-histogram
