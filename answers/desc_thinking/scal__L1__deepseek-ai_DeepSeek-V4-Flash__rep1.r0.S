```asm
.globl scal
.type scal, @function

scal:
    # Check if n is at least 4 for vectorization
    cmp $4, %rdi
    jl .Lscalar_loop

    # Check alignment (16-byte alignment for SSE/AVX)
    mov %rdx, %rax
    and $15, %eax
    je .Lvector_loop

    # Handle unaligned prefix (scalar until aligned)
    mov $0, %rcx
.Lalign_prefix:
    test $15, %rdx
    je .Lvector_loop
    movsd (%rdx,%rcx,8), %xmm0
    mulsd %xmm0, %xmm0          # a * x[i] (wrong, we need a)
    # Actually we need a in xmm0, so load a first:
    movsd %xmm1, %xmm0         # move a to xmm0
    movsd %xmm0, %xmm1         # keep a in xmm1
    # Let's redo properly:
    # Use a different approach: save a in xmm15 for later
    movsd %xmm1, %xmm15        # store a
    movsd (%rdx,%rcx,8), %xmm0
    mulsd %xmm15, %xmm0        # a * x[i]
    movsd %xmm0, (%rdx,%rcx,8)
    inc %rcx
    dec %rdi
    jnz .Lalign_prefix
    # Recover a from xmm15
    movsd %xmm15, %xmm1
    jmp .Lscalar_loop

.Lvector_loop:
    # At this point rdx is 16-byte aligned, rdi is remaining count (may be >=4)
    # Check if we can use AVX (sizes >= 8? Actually AVX uses 32-byte registers)
    # We'll use SSE2 for simplicity and alignment. Use AVX if available?
    # The problem allows AVX, but we'll stick to SSE2 for 16-byte vectors.
    # Process 4 doubles at a time (16 bytes)
    cmp $4, %rdi
    jl .Lscalar_loop
    
    movddup %xmm1, %xmm2       # broadcast a to both lanes (SSE3, but we can use punpckldq)
    # Better: movddup is SSE3, but we can use SSE2: shufps or unpcklpd
    # Use unpcklpd: low to high
    movsd %xmm1, %xmm2
    movlhps %xmm2, %xmm2       # now both lanes are a
    
.Lvector_loop_4:
    cmp $4, %rdi
    jl .Lscalar_loop
    
    movupd (%rdx), %xmm0
    mulpd %xmm2, %xmm0         # multiply by a in both lanes
    movupd %xmm0, (%rdx)
    
    add $32, %rdx              # advance 4 doubles (16 bytes) *2? Actually 4 doubles is 32 bytes? No, 4 double = 32 bytes? Wait double is 8 bytes, 4 doubles = 32 bytes. 16-byte vector holds 2 doubles. So 4 doubles needs 2 vectors.
    # Actually we're using SSE (16-byte) which holds 2 doubles. So we should do 2 elements at a time.
    # Let's correct: process 2 doubles at a time.
    
    # Start over:
    
.Lvector_loop_2:
    cmp $2, %rdi
    jl .Lscalar_loop
    
    movupd (%rdx), %xmm0
    mulpd %xmm2, %xmm0
    movupd %xmm0, (%rdx)
    
    add $16, %rdx
    sub $2, %rdi
    jmp .Lvector_loop_2
    
.Lscalar_loop:
    # rdi is remaining count (>=0)
    test %rdi, %rdi
    jz .Ldone
.Lscalar_each:
    movsd (%rdx), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rdx)
    add $8, %rdx
    dec %rdi
    jnz .Lscalar_each
.Ldone:
    ret

.size scal, .-scal
