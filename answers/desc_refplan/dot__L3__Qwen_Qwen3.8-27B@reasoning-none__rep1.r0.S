    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    movq    %rdi, %rax
    andq    $-4, %rax              # rax = n & ~3

    vpxor   %ymm0, %ymm0           # ymm0 = 0.0 (accumulator for 4 lanes)

    movq    %rax, %rcx             # rcx = remaining vector elements (multiple of 4)

.Lvec_loop:
    testq   %rcx, %rcx
    je      .Lvec_done
    vload   # can't use vload, use actual loads

    # Load 4 doubles from x at rsi+rcx*8 ... but rcx is in elements, we want offset
    # Actually, let's use rsi and rdx as running pointers.
    # Offset = rcx * 8 bytes

    vmulpd  8(%rsi,%rcx,8), %ymm0, %ymm1   # ymm1 = y[rcx..rcx+3] ... 
    # Wait: we need x[i]*y[i], so load both and multiply.

    # Load x[rcx .. rcx+3]
    vload   # no such instruction name

    # Use vaddpd? No, need vmulpd.
    # Load x into ymm1, load y into ymm2, multiply.
    # But we only have ymm0, ymm1 available (caller-saved ymm2-ymm15 also available but let's be careful).

    # Since we can use any ymm register (all are caller-saved in AVX context),
    # let's use ymm1 and ymm2 as temporaries.

    # ymm1 = x[rcx..rcx+3]
    # ymm2 = y[rcx..rcx+3]
    # ymm0 += ymm1 * ymm2

    # Offset: rcx elements * 8 bytes
    vmulpd  (%rsi,%rcx,8), %ymm1, %ymm2   # This isn't valid; need to load first

    # OK, I'll write it with explicit loads:

    # Load x
    vmovupd (%rsi,%rcx,8), %ymm1
    # Load y  
    vmovupd (%rdx,%rcx,8), %ymm2
    # Multiply and add
    vfmadd231pd %ymm1, %ymm2, %ymm0   # if FMA available, but plan says no FMA
    # Use:
    vmulpd  %ymm1, %ymm2, %ymm1       # ymm1 = x*y
    vaddpd  %ymm1, %ymm0, %ymm0       # ymm0 += x*y

    # Advance rcx by 4
    subq    $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm0 to scalar in xmm0
    # ymm0 = [a, b, c, d]
    # vextractf128 $1, %ymm0, %ymm1  # ymm1 = [c, d]
    # vaddpd %ymm1, %xmm0, %xmm0     # xmm0 = [a+c, b+d]
    # vshufpd $0x1, %xmm0, %xmm0, %xmm0  # xmm0 = [b+d, a+c]
    # vaddpd %xmm0, %xmm0, %xmm0     # xmm0 = [a+b+c+d, a+b+c+d]
    # Wait: [b+d, a+c] + [a+c, b+d] = [a+b+c+d, a+b+c+d]. Yes!

    vextractf128 $1, %ymm0, %ymm1
    vaddpd     %ymm1, %xmm0, %xmm0
    vshufpd    $0x1, %xmm0, %xmm0, %xmm0
    vaddpd     %xmm0, %xmm0, %xmm0

    # Now xmm0 has the total in lane 0 (and lane 1, but we only need lane 0 for return)
    # Result is in xmm0

    # Scalar loop for remaining elements: rax (original n) - (rcx_final + 4*iterations) 
    # Actually, elements processed in vector part = original rax (which was n & ~3)
    # Remaining = n - (n & ~3) = n & 3
    # So we need to process i from (n & ~3) to n-1, i.e., n & 3 elements.

    # Let's set up scalar loop. rax currently holds n & ~3.
    # We need a pointer to x[n&~3] and y[n&~3].
    # rsi was modified? No, we used (%rsi,%rcx,8) which doesn't modify rsi.
    # rsi still points to x, rdx still points to y.
    # So x + 8*(n&~3) = rsi + 8*rax
    # Let's use rax as the offset in elements for scalar part.

    movq    %rax, %rcx              # rcx = start index for scalar (n & ~3)
    # We need to iterate from rcx to rdi-1 (n-1)
    # Let's use rax as counter of remaining scalar elements

    movq    %rdi, %rax
    subq    %rcx, %rax              # rax = n - (n&~3) = number of scalar elements

.Lscalar:
    testq   %rax, %rax
    je      .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    decq    %rax
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
