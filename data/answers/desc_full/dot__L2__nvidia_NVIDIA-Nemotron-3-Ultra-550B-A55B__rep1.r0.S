.section .text
.globl dot
.type dot, @function
dot:
    # Arguments:
    # %rdi = n (long)
    # %rsi = x (const double *)
    # %rdx = y (const double *)

    movq    %rdi, %r8           # Save n in %r8
    shrq    $2, %rdi            # %rdi = n / 4 (vector loop count)
    andq    $3, %r8             # %r8 = n % 4 (remainder count)
    xorq    %rax, %rax          # Index = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # Zero vector accumulator

    testq   %rdi, %rdi
    jz      .Lhoriz_reduce      # Skip vector loop if n < 4

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm1      # Load 4 doubles from x
    vmovupd (%rdx,%rax,8), %ymm2      # Load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1       # Multiply x * y
    vaddpd  %ymm1, %ymm0, %ymm0       # Accumulate
    addq    $4, %rax                  # Advance index by 4
    decq    %rdi
    jnz     .Lvec_loop

.Lhoriz_reduce:
    # Horizontal sum of %ymm0 (4 doubles) into %xmm0 (1 double)
    vextractf128 $1, %ymm0, %xmm1     # Extract high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0       # Add high to low
    vhaddpd %xmm0, %xmm0, %xmm0       # Horizontal add low 128 bits

    testq   %r8, %r8
    jz      .Lreturn                  # Skip scalar loop if remainder == 0

.Lscalar_loop:
    movsd   (%rsi,%rax,8), %xmm1      # Load x[i]
    mulsd   (%rdx,%rax,8), %xmm1      # Multiply by y[i]
    addsd   %xmm1, %xmm0              # Accumulate
    addq    $1, %rax                  # Advance index
    decq    %r8
    jnz     .Lscalar_loop

.Lreturn:
    ret

.size dot, .-dot
