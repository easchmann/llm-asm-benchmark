    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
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
    vaddpd %ymm1, %ymm0, %ymm0  # ymm0 = src[i-1]+src[i] per lane
    vmovupd 8(%r10), %ymm1      # ymm1 = src[i+1..i+4]
    vaddpd %ymm1, %ymm0, %ymm0  # ymm0 = src[i-1]+src[i]+src[i+1] per lane
    vdivpd %ymm2, %ymm0, %ymm0  # divide by 3.0
    vmovupd %ymm0, (%rcx,%rax,8) # store to dst[i..i+3]  (note: use rcx for dest)

    add $4, %rax
    cmpq %r8, %rax
    jl .Lvector

.Lscalar:
    # Scalar part: i from r8 to n-2 (loop while i < n-1)
    mov %r8, %rax
    cmpq %r9, %rax              # compare i with n
    jge .Lswap

.Lscalar_loop:
    movsd -8(%rdx,%rax,8), %xmm0  # src[i-1]
    addsd (%rdx,%rax,8), %xmm0    # +src[i]
    addsd 8(%rdx,%rax,8), %xmm0   # +src[i+1]
    divsd .Lthree(%rip), %xmm0    # /3.0
    movsd %xmm0, (%rcx,%rax,8)    # dst[i]
    inc %rax
    cmpq %r9, %rax
    jl .Lscalar_loop              # condition: i < n-1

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
