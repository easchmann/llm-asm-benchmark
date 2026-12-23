.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (long), rsi = x (const double *)
    # Return value in xmm0 (double)

    # Clear vector accumulator (ymm0 = 0)
    vxorpd  %ymm0, %ymm0, %ymm0

    # Compute vector loop limit: largest multiple of 4 <= n
    movq    %rdi, %rax
    andq    $-4, %rax            # rax = n & -4

    # Element index
    xorq    %rcx, %rcx           # rcx = 0

    # Vector loop: process 4 doubles per iteration (AVX 256-bit)
.Lvector_loop:
    cmpq    %rax, %rcx
    jge     .Lvector_done

    # Load 4 doubles (unaligned)
    vmovupd (%rsi, %rcx, 8), %ymm1
    # Square each element
    vmulpd  %ymm1, %ymm1, %ymm1
    # Accumulate
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .Lvector_loop

.Lvector_done:
    # Horizontal reduction of ymm0 to low lane of xmm0
    # ymm0 = [a3, a2, a1, a0] (high to low)
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = upper 128 bits [a3, a2]
    vaddpd       %xmm1, %xmm0, %xmm0 # xmm0 = [a1+a3, a0+a2]
    vhaddpd      %xmm0, %xmm0, %xmm0 # xmm0 = [sum, sum] where sum = a0+a1+a2+a3

    # Scalar loop for remaining elements (n % 4)
    cmpq    %rdi, %rcx
    jge     .Lscalar_done

.Lscalar_loop:
    movsd   (%rsi, %rcx, 8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Lscalar_done:
    # Square root of the accumulated sum (low lane)
    vsqrtsd %xmm0, %xmm0, %xmm0

    # Clear upper YMM state to avoid AVX/SSE transition penalties
    vzeroupper

    ret

.size nrm2, .-nrm2
