.globl nrm2
.type nrm2, @function
nrm2:
    # Inputs:
    #   rdi = n (long)
    #   rsi = pointer to x (const double*)
    #
    # Returns:
    #   xmm0 = sqrt(sum of squares)

    vxorpd %ymm0, %ymm0, %ymm0      # accumulator for sums (4 lanes)
    xor    %rax, %rax               # i = 0

    # Handle main loop (4 elements at a time)
    mov    %rdi, %rcx
    and    $3, %ecx                 # remainder = n % 4
    sub    %rcx, %rdi               # n = n - remainder
    test   %rdi, %rdi
    jz     .Lhandle_remainder

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm1    # load 4 doubles
    vmulpd  %ymm1, %ymm1, %ymm1     # square each
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    add     $4, %rax                # i += 4
    cmp     %rdi, %rax
    jl      .Lloop4

    # Horizontal sum of the 4 accumulator lanes
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # Now xmm0 contains the total sum

.Lhandle_remainder:
    # Handle remaining elements (0-3)
    test   %ecx, %ecx
    jz     .Ldone

    # Load remaining elements individually
    mov    %rdi, %rax               # start at index n (main loop count)
    vxorpd %xmm1, %xmm1, %xmm1      # scalar sum = 0

.Lloop_rem:
    vmovsd (%rsi,%rax,8), %xmm2     # load one double
    vmulsd %xmm2, %xmm2, %xmm2      # square it
    vaddsd %xmm2, %xmm1, %xmm1      # accumulate
    inc    %rax
    dec    %ecx
    jnz    .Lloop_rem

    # Combine scalar sum with partial sum from main loop
    vaddsd %xmm1, %xmm0, %xmm0

.Ldone:
    # Compute square root
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret
.size nrm2, .-nrm2
