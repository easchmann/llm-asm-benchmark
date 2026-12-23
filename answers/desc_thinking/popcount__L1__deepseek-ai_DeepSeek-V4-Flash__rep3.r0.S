    .text
    .globl popcount
    .type popcount, @function

popcount:
    # System V: rdi = n, rsi = a, rdx = counts
    push %rbx
    push %r12
    
    xor %eax, %eax                    # i = 0
    test %rdi, %rdi
    jz .Ldone
    
    # Precompute mask for 16-bit lane separation
    vpcmpeqb %ymm0, %ymm0, %ymm0      # all 0xFF
    vpsrlw $8, %ymm0, %ymm0           # 0x00FF00FF... per 16-bit
    vpbroadcastq %ymm0, %ymm0         # broadcast to all lanes

.Lmain_loop:
    cmp $4, %rdi
    jl .Lscalar_loop
    
    # Process 4 elements per iteration
    vmovdqu (%rsi,%rax,8), %ymm1      # load 4 uint64_t
    
    # Extract each 64-bit to do popcount on each separately
    # Use shuffle to get individual 64-bit values
    vpxor %ymm2, %ymm2, %ymm2         # zero for unpacking
    
    # Element 0
    vmovq %xmm1, %rbx
    popcnt %rbx, %r12
    mov %r12, (%rdx,%rax,8)
    
    # Element 1
    vpsrldq $8, %xmm1, %xmm3
    vmovq %xmm3, %rbx
    popcnt %rbx, %r12
    mov %r12, 8(%rdx,%rax,8)
    
    # Element 2 - from upper 128 bits
    vextracti128 $1, %ymm1, %xmm4
    vmovq %xmm4, %rbx
    popcnt %rbx, %r12
    mov %r12, 16(%rdx,%rax,8)
    
    # Element 3
    vpsrldq $8, %xmm4, %xmm5
    vmovq %xmm5, %rbx
    popcnt %rbx, %r12
    mov %r12, 24(%rdx,%rax,8)
    
    add $4, %rax
    sub $4, %rdi
    jmp .Lmain_loop

.Lscalar_loop:
    test %rdi, %rdi
    jz .Ldone
    mov (%rsi,%rax,8), %rbx
    popcnt %rbx, %r12
    mov %r12, (%rdx,%rax,8)
    inc %rax
    dec %rdi
    jmp .Lscalar_loop

.Ldone:
    pop %r12
    pop %rbx
    ret
    .size popcount, .-popcount
