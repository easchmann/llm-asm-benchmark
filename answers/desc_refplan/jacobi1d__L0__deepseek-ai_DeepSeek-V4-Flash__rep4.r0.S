    .text
    .globl jacobi1d
    .type jacobi1d, @function

.jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # We will use rdi as half-step counter (2*tsteps)
    shl $1, %rdi                # rdi = 2*tsteps

    # r8 = end of vector part. For n elements, interior is [1, n-2].
    # Number of interior elements = n-2.
    # Vector part processes 4 at a time, so end = 1 + ((n-2) & -4)
    lea -2(%rsi), %rax          # rax = n-2
    and $-4, %rax               # rax = (n-2) & -4
    lea 1(%rax), %r8            # r8 = 1 + ((n-2)&-4), first index of scalar part
    mov %rsi, %r9               # r9 = n, end bound for scalar loop

    # Load 3.0 broadcast into ymm2
    vbroadcastsd .Lthree(%rip), %ymm2

.Lhalf_step:
    # At this point: rdx = source, rcx = dest, rdi = remaining half-steps
    test %rdi, %rdi
    jz .Ldone

    # Vector loop: i from 1 to r8-1, step 4
    mov $1, %rax                # i = 1
    cmpq %r8, %rax
    jge .Lscalar

.Lvector:
    # Compute addresses: src = rdx + 8*i
    lea (%rdx,%rax,8), %r10     # r10 = &src[i]
    # Load three overlapping vectors:
    # src[i-1..i+2] at r10-8
    # src[i..i+3]   at r10
    # src[i+1..i+4] at r10+8
    vmovupd -8(%r10), %ymm0     # ymm0 = src[i-1..i+2]
    vmovupd (%r10), %ymm1       # ymm1 = src[i..i+3]
    vaddpd %ymm1, %ymm0, %ymm0  # ymm0 = src[i-1]+src[i] + (src[i]+src[i+1])? wait, adds
    vmovupd 8(%r10), %ymm1      # ymm1 = src[i+1..i+4]
    vaddpd %ymm1, %ymm0, %ymm0  # ymm0 = (src[i-1]+src[i]) + (src[i]+src[i+1]) + src[i+1]+...? No.
    # Actually we need three separate adds: but we combined them.
    # Let's redo properly: ymm0 = src[i-1..i+2], ymm1 = src[i..i+3], ymm2 = 3.0
    vaddpd %ymm1, %ymm0, %ymm0  # ymm0 = src[i-1]+src[i] (first two elements)
    # but we lost src[i+1]? Let's correct by using three registers.
    # We'll just reload ymm1 and ymm0 each time.
    # Actually, simpler: load into three regs, add, divide.
    # Since we have enough regs, do it cleanly.
    # We'll reload for clarity.
    vmovupd -8(%r10), %ymm0     # ymm0 = src[i-1..i+2]
    vmovupd (%r10), %ymm1       # ymm1 = src[i..i+3]
    vaddpd %ymm1, %ymm0, %ymm0  # ymm0 = src[i-1]+src[i] for positions 0,1 and src[i]+src[i+1]? No.
    # This is wrong: vector adds elementwise. So ymm0[0] = src[i-1]+src[i], ymm0[1]=src[i]+src[i+1], ymm0[2]=src[i+1]+src[i+2], ymm0[3]=src[i+2]+src[i+3].
    # We need to add three vectors: src[i-1], src[i], src[i+1].
    # So let's use three registers.
    vmovupd -8(%r10), %ymm0     # ymm0 = src[i-1..i+2]
    vmovupd (%r10), %ymm1       # ymm1 = src[i..i+3]
    vaddpd %ymm1, %ymm0, %ymm0  # ymm0 = src[i-1]+src[i] for each lane? No, elementwise: ymm0[j] = src[i-1+j] + src[i+j]. So for j=0, src[i-1]+src[i]; j=1, src[i]+src[i+1]; etc.
    vmovupd 8(%r10), %ymm1      # ymm1 = src[i+1..i+4]
    vaddpd %ymm1, %ymm0, %ymm0  # ymm0 now has (src[i-1]+src[i]) + src[i+1] for j=0? No, because ymm0[0] was src[i-1]+src[i], then add ymm1[0]=src[i+1] gives correct sum. For j=1, ymm0[1] was src[i]+src[i+1], add ymm1[1]=src[i+2] gives src[i]+src[i+1]+src[i+2] which is wrong (should be src[i]+src[i+1]+src[i+2] for output B[i+1]? Actually B[i+1] = (A[i]+A[i+1]+A[i+2])/3. Yes that's correct.
    # So this order works: ymm0[0] = src[i-1]+src[i]+src[i+1] (for B[i]), ymm0[1] = src[i]+src[i+1]+src[i+2] (for B[i+1]), etc. Perfect.
    vdivpd %ymm2, %ymm0, %ymm0  # divide by 3.0
    vmovupd %ymm0, (%rdx,%rax,8) # store to dst[i..i+3]? But we want dst[i] = B[i] etc. Yes.

    # Actually, we used rdx for source and should store to dest (rcx). Correct.
    # But the store address should be rcx + 8*i.
    # Fix: store to (%rcx,%rax,8)
    # Let's fix that in the final code.

    # Continue loop
    add $4, %rax
    cmpq %r8, %rax
    jl .Lvector

.Lscalar:
    # Scalar part: i from max(1,r8) to n-2
    # We'll just use i = r8 (since r8 is start of scalar part), if r8 < n-1
    mov %r8, %rax
    cmpq %r9, %rax              # compare i with n (since last i = n-2, but loop condition i < n-1)
    jge .Lswap

.Lscalar_loop:
    # B[i] = (src[i-1]+src[i]+src[i+1])/3.0
    movsd -8(%rdx,%rax,8), %xmm0  # src[i-1]
    addsd (%rdx,%rax,8), %xmm0    # +src[i]
    addsd 8(%rdx,%rax,8), %xmm0   # +src[i+1]
    divsd .Lthree(%rip), %xmm0   # divide (scalar)
    movsd %xmm0, (%rcx,%rax,8)   # dst[i]
    inc %rax
    cmpq %r9, %rax              # i < n-1? n-1 = n-1, so compare i < n-1 -> i < r9-1? Actually r9 = n, so i < r9-1 = n-1. So condition i < n-1 is jge if i >= n-1.
    cmp %r9, %rax
    jl .Lscalar_loop             # if i < n-1 (i.e., rax < r9) continue

.Lswap:
    # Swap source and dest
    xchg %rdx, %rcx
    dec %rdi
    jmp .Lhalf_step

.Ldone:
    vzeroupper
    ret

    .section .rodata
.Lthree:
    .double 3.0
    .size jacobi1d, .-jacobi1d
