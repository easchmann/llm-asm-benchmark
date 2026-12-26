    .text
    .globl trmv
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xor %r8, %r8                 # i = 0
    
.Lrow_loop:
    # Compute row pointer: L + i*n*8
    mov %rdi, %rax
    imul %r8, %rax               # rax = i*n
    shl $3, %rax                 # rax = i*n*8
    lea (%rsi,%rax), %r11        # L_row = L + i*n*8
    
    # Process j from 0 to i inclusive
    mov %r8, %r10                # r10 = i
    inc %r10                     # r10 = i+1 (number of elements)
    
    xor %r9, %r9                 # j = 0
    vxorpd %ymm0, %ymm0, %ymm0   # vector sum = 0
    vxorpd %xmm3, %xmm3, %xmm3   # scalar sum = 0
    
    # Check if we can do vector processing (at least 4 elements)
    cmp $4, %r10
    jl .Ltail_only
    
    # Vector loop: process 4 elements at a time
.Lvec_loop:
    # Calculate remaining elements: i+1 - j
    mov %r8, %rax
    inc %rax                     # rax = i+1
    sub %r9, %rax                # rax = (i+1) - j
    cmp $4, %rax
    jl .Lvec_done                # fewer than 4 remaining
    
    vmovupd (%r11,%r9,8), %ymm1   # L[i][j..j+3]
    vmovupd (%rdx,%r9,8), %ymm2   # x[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    add $4, %r9
    jmp .Lvec_loop
    
.Lvec_done:
    # Reduce vector sum to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vmovddup %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0   # now xmm0 has the full scalar sum
    vzeroupper
    
.Ltail_only:
    # Scalar tail: process remaining elements j to i
.Ltail_loop:
    cmp %r8, %r9
    jg .Lstore_result            # if j > i, done
    
    vmovsd (%r11,%r9,8), %xmm1
    vmovsd (%rdx,%r9,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %r9
    jmp .Ltail_loop

.Lstore_result:
    # Store the sum into y[i]
    vmovsd %xmm0, (%rcx,%r8,8)
    
    inc %r8
    cmp %r8, %rdi
    jg .Lrow_loop
    
    vzeroupper
    ret
