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
    
    # r8 = n - 4 (exclusive upper bound for vector loop: i < n-4)
    leaq    -3(%rsi), %r8
    
    # ymm2 = 3.0 broadcast
    vmovapd .Lthree(%rip), %ymm2
    
    # If no half-steps, jump to done
    testq   %rdi, %rdi
    jz      .Ldone

    # rdx = source, rcx = destination
    # rdi = half-step counter

.Louter:
    # i = 1
    movl    $1, %eax
    
    # Vector loop: while (i < r8)
    cmpq    %r8, %rax
    jge     .Lscalar
    
.Lvec_loop:
    # Compute byte offset = 8 * i
    leaq    (%rax,%rax,3), %r10    # r10 = 4*i
    shll    $1, %r10               # r10 = 8*i (actually shll on r10 which is 64-bit... use shlq)
    
    # Actually leaq gives 64-bit, so:
    # r10 = 4*i (from leaq)
    # We want 8*i, so shift left by 1
    shlq    $1, %r10
    
    # Load three consecutive 256-bit (32-byte) chunks
    # src[i-1..i+2]: address = rdx + 8*(i-1) = rdx + 8*i - 8
    # src[i..i+3]:   address = rdx + 8*i
    # src[i+1..i+4]: address = rdx + 8*i + 8
    
    vmovupd -8(%rdx,%r10), %ymm0
    vmovupd (%rdx,%r10), %ymm1
    vmovupd 8(%rdx,%r10), %ymm3
    
    # Sum all three
    vaddpd  %ymm1, %ymm0, %ymm0    # ymm0 = src[i-1..i+2] + src[i..i+3]
    vaddpd  %ymm3, %ymm0, %ymm0    # ymm0 = total sum
    
    # Divide by 3
    vdivpd  %ymm2, %ymm0, %ymm0
    
    # Store to dst[i..i+3]
    vmovupd %ymm0, (%rcx,%r10)
    
    # i += 4
    addl    $4, %eax
    
    # Loop if i < r8
    cmpq    %r8, %rax
    jl      .Lvec_loop
    
    # Scalar loop: i from current to n-2 (i < rsi where rsi = n-1)
.Lscalar:
    # rax = i (either from vector loop exit or 1)
    # Check if we need scalar work
    cmpq    %rsi, %rax
    jge     .Lhalf_done
    
.Lscalar_loop:
    # i in rax
    # Compute byte offset = 8 * i
    leaq    (%rax,%rax,3), %r10    # 4*i
    shlq    $1, %r10               # 8*i
    
    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3
    vmovsd  -8(%rdx,%r10), %xmm0
    vmovsd  (%rdx,%r10), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0    # src[i-1] + src[i]
    vmovsd  8(%rdx,%r10), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    # + src[i+1]
    vdivsd  .Lthree(%rip), %xmm0   # wait, .Lthree is a double (8 bytes), but vdivsd needs xmm.
    
    # Actually, let me load the scalar 3.0 into a register first, or use a different approach.
    # I'll just use a scalar constant. Let me pre-load it.
    # Actually, I can broadcast from the rodata.
    # vdivsd takes (mem), %xmm. .Lthree is a .double which is 8 bytes, so it works for xmm.
    # But I already loaded it into ymm2. Let me use a scalar load instead.
    
    # Let me reload:
    vmovsd  .Lthree(%rip), %xmm1
    vdivsd  %xmm1, %xmm0, %xmm0
    
    vmovsd  %xmm0, (%rcx,%r10)
    
    addl    $1, %eax
    cmpq    %rsi, %rax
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
