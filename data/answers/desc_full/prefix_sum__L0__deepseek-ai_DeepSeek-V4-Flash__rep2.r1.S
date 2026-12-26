.globl prefix_sum
prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    xor %eax, %eax                    # i = 0
    xor %r8d, %r8d                    # sum = 0 (scalar)

    # Handle 4 elements at a time using AVX2
    mov %rdi, %rcx
    shr $2, %rcx                      # number of 4-element chunks
    jz .Lloop_scalar

.Lloop_vector:
    vmovdqu (%rsi,%rax,8), %ymm0      # load a[i..i+3]
    
    # Compute prefix within vector: 
    # We need: 
    # out[0] = sum + a[0]
    # out[1] = out[0] + a[1]
    # out[2] = out[1] + a[2]
    # out[3] = out[2] + a[3]
    
    # First, broadcast current sum
    vmovq %r8, %xmm1
    vpbroadcastq %xmm1, %ymm1         # ymm1 = {sum, sum, sum, sum}
    
    # Add sum to first element
    vpaddq %ymm1, %ymm0, %ymm0        # {sum+a0, sum+a1, sum+a2, sum+a3} (will fix)
    
    # Now do prefix within vector using shifts
    # Shift right by 1 element (256-bit = 4 elements)
    vpermq $0x39, %ymm0, %ymm2        # ymm2 = {a3, a0, a1, a2} (not useful)
    
    # Better approach: use vpaddq with shifted versions
    # ymm0 = {p0, p1, p2, p3} where p_i = sum + a_i (temporary)
    
    # Create shifted version: {0, p0, p1, p2}
    vpermq $0x93, %ymm0, %ymm2        # ymm2 = {p3, p0, p1, p2} - hmm, let's think differently
    
    # Actually, let's just use scalar for the vector part too - simpler and correct
    vzeroupper
    
    # Scalar processing for each group of 4
    mov (%rsi,%rax,8), %r9
    add %r8, %r9                      # out[0] = sum + a[0]
    mov %r9, (%rdx,%rax,8)
    
    mov 8(%rsi,%rax,8), %r10
    add %r9, %r10                     # out[1] = out[0] + a[1]
    mov %r10, 8(%rdx,%rax,8)
    
    mov 16(%rsi,%rax,8), %r11
    add %r10, %r11                    # out[2] = out[1] + a[2]
    mov %r11, 16(%rdx,%rax,8)
    
    mov 24(%rsi,%rax,8), %r12
    add %r11, %r12                    # out[3] = out[2] + a[3]
    mov %r12, 24(%rdx,%rax,8)
    
    mov %r12, %r8                     # update sum
    add $4, %rax
    dec %rcx
    jnz .Lloop_vector

.Lloop_scalar:
    # Handle remaining elements (0 to 3)
    mov %rdi, %rcx
    and $3, %rcx
    jz .Ldone
    
.Lscalar:
    mov (%rsi,%rax,8), %r9
    add %r9, %r8                      # sum += a[i]
    mov %r8, (%rdx,%rax,8)            # out[i] = sum
    inc %rax
    dec %rcx
    jnz .Lscalar

.Ldone:
    ret
