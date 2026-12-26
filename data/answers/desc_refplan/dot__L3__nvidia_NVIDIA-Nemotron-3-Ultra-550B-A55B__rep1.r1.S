/*
 * double dot(long n, const double *x, const double *y)
 *
 * Computes the dot product of two double-precision vectors x and y of length n.
 * Uses AVX (256-bit) for the main loop, processing 4 elements per iteration.
 * Remainder handled with scalar SSE2 instructions.
 * System V AMD64 ABI: n in %rdi, x in %rsi, y in %rdx, result in %xmm0.
 */
.section .text
.globl dot
.type dot, @function
.align 16
dot:
    /* %rdi = n, %rsi = x, %rdx = y */
    mov     %rdi, %rax            # copy n
    and     $-4, %rax             # %rax = n & -4 (largest multiple of 4 <= n)
    xor     %rcx, %rcx            # %rcx = element index i = 0
    vxorpd  %ymm0, %ymm0, %ymm0   # clear vector accumulator (4 lanes)

.Lvector_loop:
    cmp     %rax, %rcx
    jge     .Lvector_done         # if i >= n_vec, exit vector loop

    vmovupd (%rsi,%rcx,8), %ymm1  # load x[i..i+3] (unaligned)
    vmovupd (%rdx,%rcx,8), %ymm2  # load y[i..i+3] (unaligned)
    vmulpd  %ymm2, %ymm1, %ymm1   # %ymm1 = x * y
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    add     $4, %rcx              # i += 4
    jmp     .Lvector_loop

.Lvector_done:
    /* Reduce 4 lanes in %ymm0 to a single scalar in %xmm0 */
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits (lanes 2,3) -> %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0  # add high to low -> [sum0+sum2, sum1+sum3]
    vhaddpd      %xmm0, %xmm0, %xmm0  # horizontal add adjacent -> both lanes = total sum
    vhaddpd      %xmm0, %xmm0, %xmm0  # again (redundant but safe)

.Lscalar_loop:
    cmp     %rdi, %rcx
    jge     .Ldone                  # if i >= n, finish
    vmovsd  (%rsi,%rcx,8), %xmm1    # load x[i]
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1  # %xmm1 *= y[i]
    vaddsd  %xmm1, %xmm0, %xmm0     # scalar accumulate into low lane
    inc     %rcx                    # i += 1
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper                      # clear upper YMM state, keep %xmm0
    ret

.size dot, .-dot
