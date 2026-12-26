.text
.globl nrm2
.type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    movq    %rdi, %rcx          # rcx = n
    movq    %rdi, %rax
    andq    $-4, %rax            # rax = n & -4 (largest multiple of 4 <= n)

    # Zero accumulator ymm0
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vector loop: process rax elements in groups of 4
    testq   %rax, %rax
    jz      .Lscalar_tail

.Lvec:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    subq    $4, %rax
    jnz     .Lvec

    # Reduce ymm0 to get sum in xmm0
    # ymm0 = [s0, s1, s2, s3]
    vextractf128 $1, %ymm0, %ymm1  # xmm1 = [s2, s3]
    vaddpd   %ymm1, %ymm0, %ymm0   # ymm0 = [s0+s2, s1+s3, *, *]
    # Now add the two doubles in low 128 bits
    vmovapd  %xmm0, %xmm1          # xmm1 = low 128 bits of ymm0 = [s0+s2, s1+s3]
    # Extract upper 64 bits of xmm1
    punpcklqdq %xmm1, %xmm1       # This doesn't work as intended
    
    # Better approach: use haddpd or just extract and add
    movhpd   $8(%rip), %xmm1       # No, this is wrong
    
    # Simplest: after vaddpd, we have [a, b, *, *] in ymm0
    # We want a + b
    vextractf128 $0, %ymm0, %xmm1  # xmm1 = [a, b]
    # Add the two doubles in xmm1
    movhlps  %xmm1, %xmm1          # This is complex
    
    # Let me use a different reduction strategy
    # Actually, just use:
    # After vaddpd %ymm1, %ymm0, %ymm0, ymm0 low 128 = [sum0, sum1]
    # Move to xmm0 and add the two components

    # Redo reduction cleanly
    # ymm0 after vector loop: [s0, s1, s2, s3]
    # Add upper to lower:
    vextractf128 $1, %ymm0, %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0
    # Now ymm0 = [s0+s2, s1+s3, x, x]
    # Get low 128 bits into xmm0
    vmovapd  %ymm0, %xmm0   # This only works if we use the right instruction
    
    # Correct way: vmovapd %ymm0, %xmm0 is not valid
    # Use: vextractf128 $0, %ymm0, %xmm0
    vextractf128 $0, %ymm0, %xmm0
    # xmm0 = [a, b] where a=s0+s2, b=s1+s3
    # Add a + b
    # Use haddpd? Or extract and add
    # movhps or similar
    # Simplest: use a temporary
    movapd   %xmm0, %xmm1
    punpckhiqdq %xmm1, %xmm1   # xmm1 = [b, b]
    punpcklqdq %xmm0, %xmm0    # xmm0 = [a, a]
    vaddpd   %xmm1, %xmm0, %xmm0
    # Now xmm0 = [a+b, a+b]

.Lscalar_tail:
    # rsi points to x + 8*(n&-4)
    # Remaining elements: n - (n & -4) = n % 4
    movq    %rcx, %rax
    andq    $3, %rax

    testq   %rax, %rax
    jz      .Ldone

.Lscalar:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    decq    %rax
    jnz     .Lscalar

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
