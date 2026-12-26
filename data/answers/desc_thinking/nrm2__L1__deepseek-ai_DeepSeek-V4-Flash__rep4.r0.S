.globl nrm2
.text

# double nrm2(long n, const double *x)
# Computes sqrt(sum_i x[i]^2)

nrm2:
    # Using SSE2 and AVX instructions
    # We'll accumulate partial sums in vector registers

    xorps   %xmm0, %xmm0          # zero accumulator (broadcast for later)

    # Handle scalar part when n is small or odd
    mov     %rdi, %rcx            # rcx = n (count)
    mov     %rsi, %rdx            # rdx = x pointer

    # Check for large n to use vectorized loop
    cmp     $4, %rcx
    jl      .Lscalar

    # Vectorized loop processing 4 doubles per iteration
    xor     %eax, %eax            # i = 0
    mov     $4, %r8d              # step size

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
    vaddpd  %xmm3, %xmm1, %xmm1   # add two halves

    vmovapd %xmm1, %xmm0          # %

    # Now handle remainder (n % 4)
    mov     %rcx, %r9
    and     $3, %r9               # remainder = n % 4
    test    %r9, %r9
    jz      .Ldone

    # Scalar remainder loop
    mov     %rcx, %r10
    sub     %r9, %r10             # start index = n - remainder
    shl     $3, %r10              # *8 for byte offset of start
    
    xorps   %xmm2, %xmm2          # local sum for remainder

.Lscalar_rem:
    movsd   (%rdx,%r10), %xmm3    # load one double
    mulsd   %xmm3, %xmm3          # square
    addsd   %xmm3, %xmm2          # accumulate

    add     $8, %r10
    dec     %r9
    jnz     .Lscalar_rem

    # Add remainder sum to main sum
    addsd   %xmm2, %xmm0

    jmp     .Ldone

.Lscalar:
    # Small n: scalar loop
    xorps   %xmm0, %xmm0          # sum = 0.0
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
