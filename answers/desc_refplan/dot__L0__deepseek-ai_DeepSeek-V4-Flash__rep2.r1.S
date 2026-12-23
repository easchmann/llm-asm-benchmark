    .text
    .globl dot
    .type dot, @function
dot:
    # System V AMD64: n = rdi, x = rsi, y = rdx
    # return in xmm0

    # Clear accumulator
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Calculate n rounded down to multiple of 4
    mov    %edi, %eax
    and    $-4, %eax
    
    # Initialize index i = 0
    xor    %ecx, %ecx
    
    # Check if vector loop should run
    test   %eax, %eax
    jz     .Lreduce           # skip vector loop if n < 4

.Lvector:
    vmovupd (%rsi,%rcx,8), %ymm1    # load x[i..i+3]
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1  # multiply by y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    add     $4, %ecx
    cmp     %eax, %ecx
    jl      .Lvector

.Lreduce:
    # Reduce 4 partial sums to 1
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # add upper and lower halves
    # Now xmm0 has [s0+s2, s1+s3]
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # add the two remaining lanes

.Lscalar:
    # Handle remaining elements (n % 4)
    cmp     %edi, %ecx
    jge     .Ldone
.Lscalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %ecx
    cmp     %edi, %ecx
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
