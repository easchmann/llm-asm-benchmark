/*
 * nrm2: Compute the Euclidean norm of a vector.
 *       double nrm2(long n, const double *x)
 *
 *       x has n elements. n >= 1.
 *       Returns sqrt(sum(x[i]^2)).
 *
 * Uses AVX2 to process 4 doubles at a time.
 * No calls to other functions.
 */
    .text
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    # System V AMD64: rdi = n (long), rsi = x (const double*)
    # We'll accumulate partial sums in ymm0 (4 doubles).
    # Also use ymm1 as a zero for initializing, and ymm2 for zeroing the upper part.

    vxorpd  %ymm0, %ymm0, %ymm0      # acc = 0.0 (4 doubles)
    
    # Handle n >= 4 with a loop. We'll use rcx as the loop counter (i).
    # We'll compute how many full groups of 4 we can process.
    movq    %rdi, %rcx               # rcx = n
    shrq    $2, %rcx                 # rcx = n / 4 (number of 4-element groups)
    je      .Ltail                   # if n < 4, skip loop

    # Align pointer to 32 bytes for possible alignment? We won't assume alignment,
    # but we can just process unaligned with vmovupd.
    .align  16
.Lloop4:
    vmovupd (%rsi), %ymm2            # load 4 doubles from x[i..i+3]
    vmulpd  %ymm2, %ymm2, %ymm2      # square each element
    vaddpd  %ymm2, %ymm0, %ymm0      # acc += squares
    addq    $32, %rsi                # move pointer by 4 doubles
    decq    %rcx
    jnz     .Lloop4

.Ltail:
    # There are (n % 4) remaining elements (0,1,2,3).
    # We'll use a mask to process them with a single masked load? 
    # Simpler: handle manually with scalar code for tail.
    # Compute remainder = n & 3
    movq    %rdi, %rax
    andq    $3, %rax                 # remainder in rax
    jz      .Ldone                   # if remainder == 0, skip tail

    # Process remainder elements (1 to 3) using scalar or maybe 128-bit.
    # Since remainder is small, scalar is fine.
    # Keep rsi pointing to the next element after the last group.
    # rcx = remainder, we'll use rdx as index.
    movq    %rax, %rcx               # rcx = remainder
    xorl    %edx, %edx               # i = 0
    .align  16
.Ltail_loop:
    movsd   (%rsi,%rdx,8), %xmm2     # load single double
    mulsd   %xmm2, %xmm2             # square
    addsd   %xmm2, %xmm0             # add to low double of acc (ymm0's low lane)
    incq    %rdx
    decq    %rcx
    jnz     .Ltail_loop

.Ldone:
    # Now we need to sum all 4 lanes of ymm0 and take sqrt.
    # We'll use vhaddpd to reduce.
    vhaddpd %ymm0, %ymm0, %ymm1      # ymm1 = [ (a0+a1), (a2+a3), (a0+a1), (a2+a3) ]
    vperm2f128 $0x01, %ymm1, %ymm1, %ymm2   # ymm2 = high 128 bits of ymm1
    vaddpd  %ymm1, %ymm2, %ymm0      # ymm0 = (a0+a1+a2+a3) duplicated in both lanes
    vmovsd  %xmm0, %xmm0             # just to be safe, but we can take sqrt directly
    vsqrtsd %xmm0, %xmm0, %xmm0      # sqrt of scalar in low double

    # Return value in xmm0 (low double)
    ret
    .size   nrm2, .-nrm2
