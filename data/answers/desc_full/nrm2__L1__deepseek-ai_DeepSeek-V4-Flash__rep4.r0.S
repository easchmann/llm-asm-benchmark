    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    # Compute sum of squares using AVX2 ymm registers
    vxorpd %ymm0, %ymm0, %ymm0          # acc = 0 (4 doubles)
    vxorpd %ymm1, %ymm1, %ymm1          # acc2 = 0 (4 doubles)
    xor     %eax, %eax                  # i = 0
    mov     %rdi, %rcx                  # n
    shr     $2, %rcx                    # n/4 blocks (4 doubles per iteration)
    test    %rcx, %rcx
    je      .Lscalar_loop

.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm2        # load 4 doubles
    vmulpd  %ymm2, %ymm2, %ymm2         # square them
    vaddpd  %ymm2, %ymm0, %ymm0         # accumulate in ymm0
    add     $4, %eax
    dec     %rcx
    jnz     .Lvector_loop

    # Reduce ymm0 to scalar
    vhaddpd %ymm0, %ymm0, %ymm0         # horizontal add pairs
    vperm2f128 $1, %ymm0, %ymm0, %ymm1   # get upper half
    vaddpd  %ymm1, %ymm0, %ymm0         # combine

    # Now handle any remaining elements (n % 4)
    mov     %rdi, %rcx
    and     $3, %rcx                    # remainder count
    test    %rcx, %rcx
    jz      .Ldone

    # We have the partial sum in xmm0 (low 64 bits)
    vmovq   %xmm0, %xmm2                # move low double to xmm2 for scalar ops
    vxorpd  %xmm3, %xmm3, %xmm3         # scalar accumulator

.Lscalar_loop:
    movsd   (%rsi,%rax,8), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    inc     %eax
    dec     %rcx
    jnz     .Lscalar_loop

    addsd   %xmm2, %xmm3                # add vector partial

    # Now xmm3 contains the final sum
    sqrtsd  %xmm3, %xmm0
    ret

.Ldone:
    # xmm0 low double contains the sum from vector part
    sqrtsd  %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
