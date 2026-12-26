    .globl jacobi1d
    .text
    .p2align 4

    .section .rodata
    .p2align 4
.L3vec:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0

    .text
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # We do 2*tsteps half-steps.
    # rdi will hold the remaining half-steps count.
    shl $1, %rdi                # rdi = 2 * tsteps
    
    mov %rsi, %r9
    dec %r9                     # r9 = n - 1 (end of interior, exclusive)
    
    # Compute r8: end of vector part
    # i starts at 1, step 4, while i < r8
    # We need to process indices 1 to n-2 (inclusive), which is n-2 elements.
    # Number of full vector chunks of 4: (n-2) / 4
    # The vector part processes indices starting from 1.
    # Let count = n - 2.
    # vec_count = count & ~3  (multiple of 4 <= count)
    # r8 = 1 + vec_count. The loop runs while i < r8.
    # So if n=4, count=2, vec_count=0, r8=1. Loop i<1 (i=1) -> false. No vec. Scalar 1,2. Correct.
    # If n=5, count=3, vec_count=0, r8=1. No vec. Scalar 1,2,3. Correct.
    # If n=6, count=4, vec_count=4, r8=5. Loop i<5 (i=1,5->false? No 1<5 true, 5<5 false). 
    # Wait, if r8=5, i starts at 1. 1<5, process i=1 (indices 1,2,3,4? No).
    # The vector instruction at i processes B[i], B[i+1], B[i+2], B[i+3].
    # We want to process B[1], B[2], B[3], B[4] when n=6 (indices 1..4).
    # If we process i=1, we compute B[1..4]. This is correct for n=6.
    # Then i becomes 5. 5 < 5 is false. Stop.
    # So r8 should be 1 + (count & -4).
    # My previous calculation:
    # mov %rsi, %rax
    # sub $2, %rax   # n-2
    # and $-4, %rax  # (n-2) & -4
    # add $1, %rax   # 1 + ((n-2) & -4)
    # This looks correct.
    
    mov %rsi, %rax
    sub $2, %rax                # rax = n - 2
    and $-4, %rax               # rax = (n-2) & -4
    add $1, %rax                # rax = 1 + ((n-2) & -4) = r8
    mov %rax, %r8
    
    # Load 3.0 into ymm2
    vmovapd .L3vec(%rip), %ymm2
    
    # Main loop over half-steps
.Lhalf_step_loop:
    test %rdi, %rdi
    jle .Ldone
    
    # Vector part: i from 1 to r8-1 (exclusive), step 4
    mov $1, %rax                # i = 1
    # Loop: while rax < r8
.Lvec_inner:
    cmp %r8, %rax
    jge .Lvec_done
    
    # Load src[i-1..i+2], src[i..i+3], src[i+1..i+4]
    # Addresses: src + 8*i - 8, src + 8*i, src + 8*i + 8
    
    vmovupd -8(%rdx,%rax,8), %ymm0      # src[i-1]..src[i+2]
    vmovupd  0(%rdx,%rax,8), %ymm1      # src[i]..src[i+3]
    vmovupd  8(%rdx,%rax,8), %ymm3      # src[i+1]..src[i+4]
    
    # Now add them
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vdivpd %ymm2, %ymm0, %ymm0          # divide by 3.0
    
    # Store to dst[i..i+3]
    vmovupd  0(%rcx,%rax,8), %ymm0
    
    add $4, %rax
    jmp .Lvec_inner
.Lvec_done:
    
    # Scalar part: i from rax (which is >= r8) to n-2 (i.e., while rax < r9)
    # If rax < 1, set it to 1 (shouldn't happen, but just in case)
    cmp $1, %rax
    jb .Lset_rax_1
    jmp .Lcheck_scalar
.Lset_rax_1:
    mov $1, %rax
.Lcheck_scalar:
    cmp %r9, %rax
    jge .Lscalar_done
.Lscalar_inner:
    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    # rax = i
    vmovsd -8(%rdx,%rax,8), %xmm0       # src[i-1]
    vmovsd  0(%rdx,%rax,8), %xmm1       # src[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%rdx,%rax,8), %xmm1       # src[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0         # divide by 3.0
    vmovsd  %xmm0, 0(%rcx,%rax,8)
    
    inc %rax
    cmp %r9, %rax
    jl .Lscalar_inner
.Lscalar_done:
    
    # Swap rdx and rcx
    xchg %rdx, %rcx
    
    dec %rdi
    jmp .Lhalf_step_loop

.Ldone:
    vzeroupper
    ret
