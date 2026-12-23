.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (long), rsi = x (const double *)
    # Return: xmm0 = sqrt(sum(x[i]*x[i]))

    vxorpd   %ymm0, %ymm0, %ymm0      # Zero vector accumulator (4 doubles)

    mov      %rdi, %rax               # rax = n
    and      $-4, %rax                # rax = n & -4 (largest multiple of 4 <= n)
    xor      %rcx, %rcx               # rcx = element index i = 0

.Lvec_loop:
    cmp      %rax, %rcx
    jge      .Lvec_done

    vmovupd  (%rsi, %rcx, 8), %ymm1   # Load 4 doubles (unaligned)
    vmulpd   %ymm1, %ymm1, %ymm1      # Square each element
    vaddpd   %ymm1, %ymm0, %ymm0      # Accumulate squares
    add      $4, %rcx                 # i += 4
    jmp      .Lvec_loop

.Lvec_done:
    # Reduce ymm0 (4 lanes) to a single scalar in low lane of xmm0
    vextractf128 $1, %ymm0, %xmm1     # High 128 bits -> xmm1
    vaddpd   %xmm1, %xmm0, %xmm0      # Add high to low (xmm0 now has 2 partial sums)
    vpermilpd $1, %xmm0, %xmm1        # Swap the two lanes in xmm0 -> xmm1
    vaddsd   %xmm1, %xmm0, %xmm0      # Add high lane to low lane (result in xmm0 low)

    # Scalar tail loop for remaining elements (n % 4)
    # rcx = current index, rdi = original n
.Lscalar_loop:
    cmp      %rdi, %rcx
    jge      .Lscalar_done

    vmovsd   (%rsi, %rcx, 8), %xmm1   # Load double
    vmulsd   %xmm1, %xmm1, %xmm1      # Square
    vaddsd   %xmm1, %xmm0, %xmm0      # Accumulate
    inc      %rcx
    jmp      .Lscalar_loop

.Lscalar_done:
    vsqrtsd  %xmm0, %xmm0, %xmm0      # Square root of accumulated sum
    vzeroupper                        # Clear upper YMM state for ABI compliance
    ret

.size nrm2, .-nrm2
