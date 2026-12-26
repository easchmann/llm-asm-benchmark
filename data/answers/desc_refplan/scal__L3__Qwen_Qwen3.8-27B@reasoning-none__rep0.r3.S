    .globl scal
    .text

scal:
    # rdi = n
    # rsi = x
    # xmm0 = a (double)

    # Save n in ecx for later comparison
    movl    %edi, %ecx        # ecx = n

    # Check if n is large enough for the vector loop
    # Vector loop processes 4 doubles at a time, so we need at least 4 elements
    # We want to process floor(n/4)*4 elements in the vector part
    # Let rax = n & ~3 (or n & -4)
    movl    %edi, %eax
    andl    $-4, %eax         # eax = n & -4 (end of vector part)

    # If n < 4, skip vector loop
    cmpl    $3, %eax
    jle     .Lskip_vec        # if n < 4, jump to scalar tail

    # Broadcast a to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Set up vector loop
    # We'll iterate from 0 to (n & -4), step 4
    # Use rcx as the counter, starting at 0
    xorl    %ecx, %ecx        # ecx = 0 (current index)

    # rsi points to x[0]
    # We need to go up to n & -4 elements
    .Lvec_loop:
    # Load x[i..i+3] using scaled index
    # Address = rsi + rcx*8*4 = rsi + rcx*32
    # But we can use a simpler approach: use a pointer that increments
    # Actually, let's use a different approach with a base pointer
    # Let's reload: addr = rsi + (rcx * 32)
    # We can compute: leaq (%rsi, %rcx, 32), %rdx  but that's extra work
    # Instead, let's use a different loop structure with a pointer
    
    # Actually, let's just use the addressing mode properly
    # The issue is that 4*(%rsi,%rcx,8) is not valid. 
    # We need: (%rsi, %rcx, 8) gives rsi + rcx*8, which is element rcx
    # To get 4 elements at index rcx, we need rsi + rcx*32
    # We can do: (%rsi, %rcx, 32) but rcx is 32-bit, so we need to be careful
    
    # Let me restructure: use a pointer approach
    # Reset: let's just use simple incrementing pointer for the vector loop
    
    # Actually, the cleanest fix: use a separate pointer for the vector loop
    # Let me rewrite the approach
    
    # For now, let's use: vmovupd (%rsi, %rcx, 8) would give us x[rcx] only (1 element)
    # We need 4 elements: x[rcx], x[rcx+1], x[rcx+2], x[rcx+3]
    # The address for the first of these is rsi + rcx*8
    # But we need to load 32 bytes starting from that address
    # So: vmovupd 0(%rsi, %rcx, 8), %ymm1  -- no, that's not right either
    # %rcx is 32-bit, so %rcx*8 is at most 2^32*8 bytes, which should be fine
    # But the addressing mode (%rsi, %rcx, 8) means rsi + rcx*8
    # To load 32 bytes from rsi + rcx*32, we need (%rsi, %rcx, 32)
    # But wait, rcx counts the number of 4-element groups, so:
    # Element index for the start of group i is i*4
    # Address = rsi + i*4*8 = rsi + i*32
    # So we need scaling by 32. But x86-64 only allows scale factors 1, 2, 4, 8.
    # 32 = 4*8, so we can't do it directly with rcx.
    
    # Better approach: use a pointer that we increment by 32 each iteration
    # Let me redo this properly.
    
    # Reload rsi to point to start, use a local pointer
    # Actually, let me just use a different structure. Let me use rdx as a pointer.
    
    # I'll restart the vector loop setup properly
    leaq    0(%rsi), %rdx     # rdx = x (current pointer for vector loop)
    leaq    (%rsi, %eax, 8), %rax  # rax = x + (n&-4)*8 (end of vector part)
    
    xorl    %ecx, %ecx        # not needed anymore if using pointers
    
    .Lvec_loop2:
    vmovupd 0(%rdx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, 0(%rdx)
    addq    $32, %rdx
    cmpq    %rax, %rdx
    jl      .Lvec_loop2
    
    # After vector loop, rdx points to start of scalar tail
    # rax holds the count of vector elements processed (n & -4)
    # Update rsi to rdx for scalar tail
    movq    %rdx, %rsi
    
    # Scalar tail: process remaining elements
    # Number of remaining elements = n - (n & -4)
    movl    %edi, %ecx
    subl    %eax, %ecx        # ecx = remaining count
    
    jz      .Ldone

    .Lscalar_loop:
    vmulsd  0(%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rsi)
    addq    $8, %rsi
    decl    %ecx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.Lskip_vec:
    # Scalar-only path: process all n elements
    movl    %edi, %ecx        # ecx = n
    
    jz      .Ldone

    .Lscalar_only_loop:
    vmulsd  0(%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rsi)
    addq    $8, %rsi
    decl    %ecx
    jnz     .Lscalar_only_loop

    jmp     .Ldone
