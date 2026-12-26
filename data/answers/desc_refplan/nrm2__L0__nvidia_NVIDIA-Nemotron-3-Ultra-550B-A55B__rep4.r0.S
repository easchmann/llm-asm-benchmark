.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (long)
    # rsi = x (const double *)
    # Return sqrt(sum(x[i]*x[i])) in xmm0

    # Clear vector accumulator (ymm0 = 0)
    vxorpd  %ymm0, %ymm0, %ymm0

    # Compute vector loop limit: n_vec = n & -4
    mov     %rdi, %rax
    and     $-4, %rax          # rax = n_vec (multiple of 4)
    xor     %rcx, %rcx         # rcx = element index i = 0

    # Check if vector loop has any iterations
    test    %rax, %rax
    jz      .Lscalar_loop      # Skip vector loop if n < 4

.Lvector_loop:
    # Load 4 doubles (unaligned)
    vmovupd (%rsi,%rcx,8), %ymm1
    # Square them
    vmulpd  %ymm1, %ymm1, %ymm1
    # Accumulate
    vaddpd  %ymm1, %ymm0, %ymm0
    # Increment index by 4
    add     $4, %rcx
    # Loop while i < n_vec
    cmp     %rax, %rcx
    jl      .Lvector_loop

    # Horizontal reduction of ymm0 (4 lanes) -> xmm0 (low lane)
    # Extract high 128 bits to xmm1
    vextractf128 $1, %ymm0, %xmm1
    # Add high 128 to low 128 (xmm0 = [sum0+sum2, sum1+sum3])
    vaddpd  %xmm1, %xmm0, %xmm0
    # Horizontal add within xmm0 -> both lanes hold total sum
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar_loop:
    # Scalar cleanup for remaining elements (i from n_vec to n-1)
    cmp     %rdi, %rcx
    jge     .Ldone_scalar
.Lscalar_iter:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lscalar_iter

.Ldone_scalar:
    # Square root of the accumulated sum (low lane of xmm0)
    vsqrtsd %xmm0, %xmm0, %xmm0

    # Clean up upper YMM state for ABI compliance
    vzeroupper

    ret

.size nrm2, .-nrm2
