.globl nrm2
.text

# double nrm2(long n, const double *x)
# Computes sqrt(sum_i x[i]^2)

nrm2:
    # Using SSE2 and AVX instructions
    # We'll accumulate partial sums in vector registers
    
    mov     %rdi, %rcx            # rcx = n (count)
    mov     %rsi, %rdx            # rdx = x pointer
    
    # Check if n is large enough for vectorization
    cmp     $4, %rcx
    jl      .Lscalar_all
    
    # Vectorized loop processing 4 doubles per iteration
    xor     %eax, %eax            # i = 0
    vxorpd  %ymm1, %ymm1, %ymm1   # ymm1 = 0.0 (accumulator)
    
.Lloop:
    # Process 4 elements: load, multiply, add
    vmovupd (%rdx,%rax,8), %ymm2  # load 4 doubles
    vmulpd  %ymm2, %ymm2, %ymm2   # square each
    vaddpd  %ymm2, %ymm1, %ymm1   # accumulate
    
    add     $4, %eax              # i += 4
    cmp     %rcx, %rax
    jl      .Lloop
    
    # Horizontal sum of ymm1
    vextractf128 $1, %ymm1, %xmm3 # high 128 bits -> xmm3
    vaddpd  %xmm3, %xmm1, %xmm1   # add two halves (xmm1 = xmm1_lo + xmm1_hi)
    
    # Now sum the two doubles in xmm1
    vmovapd %xmm1, %xmm0          # xmm0 = low part
    vunpckhpd %xmm1, %xmm1, %xmm2 # xmm2 = high double
    vaddsd  %xmm2, %xmm0, %xmm0   # xmm0 = low + high
    
    # Handle remainder (n % 4)
    mov     %rcx, %r9
    and     $3, %r9               # remainder = n % 4
    test    %r9, %r9
    jz      .Ldone
    
    # Process remainder elements starting from index (n - remainder)
    mov     %rcx, %r10
    sub     %r9, %r10             # start index = n - remainder
    imul    $8, %r10, %r10        # byte offset
    
.Lscalar_rem:
    movsd   (%rdx,%r10), %xmm2    # load one double
    mulsd   %xmm2, %xmm2          # square
    addsd   %xmm2, %xmm0          # accumulate into main sum
    
    add     $8, %r10
    dec     %r9
    jnz     .Lscalar_rem
    
    jmp     .Ldone
    
.Lscalar_all:
    # Small n: scalar loop
    xorpd   %xmm0, %xmm0          # sum = 0.0
    xor     %eax, %eax            # i = 0
    
.Lscalar_loop:
    movsd   (%rdx,%rax,8), %xmm1  # load x[i]
    mulsd   %xmm1, %xmm1          # square
    addsd   %xmm1, %xmm0          # sum += x[i]^2
    
    inc     %rax
    cmp     %rcx, %rax
    jl      .Lscalar_loop
    
.Ldone:
    sqrtsd  %xmm0, %xmm0          # sqrt(sum)
    ret
