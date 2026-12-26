    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .text
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Compute number of half-steps: 2 * tsteps
    leaq    (%rsi,%rsi), %rdi
    
    # rsi = n - 1 (upper bound for scalar loop: i < n-1)
    decq    %rsi
    
    # r8 = 1 + ((n-2) & -4) = start of scalar region
    # n-2 = number of interior elements. We want largest multiple of 4 <= n-2, plus 1.
    # n-2 = (n-2). (n-2) & -4 = (n-2) - ((n-2)%4). 
    # 1 + ((n-2)&-4) = n-2 - ((n-2)%4) + 1
    # Alternatively: r8 = 1 + ((n-2) & -4)
    # Since n >= 3, n-2 >= 1.
    # Let's compute: r8 = ((n - 2) & -4) + 1
    # (n-2) & -4: we can do (n-2) - ((n-2) % 4)
    # Or: (n-2) & -4 = (n-2) & 0xFFFFFFFFFFFFFFFC
    # Let's just compute it directly.
    # n is in %rsi originally, but we modified it. Let me save n first.
    
    # Wait, I need to fix the plan. Let me restart with proper register usage.
    
    # Let me redo this carefully.
    
    # Entry: rdi=tsteps, rsi=n, rdx=A, rcx=B
    # Save n to a register, say r11
    movq    %rsi, %r11        # r11 = n
    
    # half-steps = 2 * tsteps
    leaq    (%rdi,%rdi), %rdi
    
    # upper bound for interior: n-1 (exclusive for scalar: i < n-1)
    # n-1 in rsi? No, rsi is n. Let me use r12 = n-1
    leaq    -1(%r11), %r12    # r12 = n - 1
    
    # Vector loop upper bound: i < 1 + ((n-2) & -4)
    # n-2 = r11 - 2
    # Let me compute vec_end = 1 + ((n-2) & -4)
    # (n-2) & -4: mask off low 2 bits
    # n-2 in a temp
    leaq    -2(%r11), %rax    # rax = n - 2
    andq    $-4, %rax         # rax = (n-2) & -4  [since -4 is 0xFFFFFFFFFFFFFFFC]
    addq    $1, %rax          # rax = 1 + ((n-2) & -4) = vec_end
    movq    %rax, %r8         # r8 = vec_end
    
    # Load 3.0 into ymm2 (broadcast)
    vmovapd .Lthree(%rip), %ymm2
    vinsertf128 $1, %ymm2, %ymm2, %ymm2  # broadcast low 128-bit to full 256-bit
    
    # If no half-steps, jump to done
    testq   %rdi, %rdi
    jz      .Ldone

    # rdx = source, rcx = destination
    # rdi = half-step counter
    # r12 = n - 1 (scalar upper bound, exclusive)
    # r8 = vec_end (vector upper bound, exclusive)

.Louter:
    # i = 1
    movl    $1, %eax
    
    # Vector loop: while (i < r8)
    cmpq    %r8, %rax
    jge     .Lscalar
    
.Lvec_loop:
    # Compute byte offset = 8 * i
    # i is in eax (32-bit), use it as 64-bit in rax for addressing
    # offset = 8 * rax
    leaq    (%rax,%rax,8), %r10    # r10 = 9 * i ... no, that's wrong.
    # Actually: 8*i = i << 3. Let me use: leaq (%rax,%rax,7) gives 8*i? No.
    # leaq (%rax,%rax,7) = rax + 7*rax = 8*rax. Yes!
    # Wait: leaq base + index*scale => (%rax,%rax,7) means rax + rax*7 = 8*rax. Correct.
    leaq    (%rax,%rax,7), %r10    # r10 = 8 * i
    
    # Load three 256-bit chunks
    # src[i-1..i+2]: rdx + 8*(i-1) = rdx + 8*i - 8
    # src[i..i+3]:   rdx + 8*i
    # src[i+1..i+4]: rdx + 8*i + 8
    vmovupd -8(%rdx,%r10), %ymm0
    vmovupd (%rdx,%r10), %ymm1
    vmovupd 8(%rdx,%r10), %ymm3
    
    # Sum all three
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    
    # Divide by 3
    vdivpd  %ymm2, %ymm0, %ymm0
    
    # Store to dst[i..i+3]
    vmovupd %ymm0, (%rcx,%r10)
    
    # i += 4
    addl    $4, %eax
    
    # Loop if i < r8
    cmpq    %r8, %rax
    jl      .Lvec_loop
    
    # Scalar loop: i from current to n-2 (i < r12 where r12 = n-1)
.Lscalar:
    # rax = i
    cmpq    %r12, %rax
    jge     .Lhalf_done
    
.Lscalar_loop:
    # i in rax
    leaq    (%rax,%rax,7), %r10    # 8 * i
    
    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3
    vmovsd  -8(%rdx,%r10), %xmm0
    vmovsd  (%rdx,%r10), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0    # src[i-1] + src[i]
    vmovsd  8(%rdx,%r10), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    # + src[i+1]
    
    # Divide by 3.0
    # Use the scalar part of ymm2 or load from memory
    vdivsd  .Lthree(%rip), %xmm0
    
    vmovsd  %xmm0, (%rcx,%r10)
    
    addl    $1, %eax
    cmpq    %r12, %rax
    jl      .Lscalar_loop
    
.Lhalf_done:
    # Swap source and destination
    xchgq   %rdx, %rcx
    
    # Decrement half-step counter
    decq    %rdi
    jnz     .Louter

.Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
