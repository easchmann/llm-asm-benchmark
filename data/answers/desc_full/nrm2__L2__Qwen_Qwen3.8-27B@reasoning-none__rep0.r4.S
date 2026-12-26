# x86-64 assembly implementation of nrm2
# double nrm2(long n, const double *x)
# System V calling convention:
#   %rdi = n (long, number of elements)
#   %rsi = x (const double *)
# Returns: %xmm0 = sqrt(sum(x[i]^2))

    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # %rdi = n, %rsi = x
    # We'll use:
    #   %rdx - loop counter (remaining elements)
    #   %rax - pointer to current position in x
    #   %xmm0 - final result (sqrt of sum)
    #   %xmm2 - scalar accumulator for sum of squares
    #   %ymm0 - vector accumulator (8 doubles)
    #   %ymm1 - temporary
    #   %xmm1 - temporary scalar

    mov     %rdi, %rdx        # %rdx = n
    mov     %rsi, %rax        # %rax = x pointer

    # Initialize scalar accumulator to 0
    vpxor   %xmm2, %xmm2, %xmm2

    # Check if n is less than 8, handle with scalar only
    cmp     $8, %rdx
    jb      .Lscalar_only

    # Vectorized loop: process 8 doubles at a time using YMM registers
    # Initialize vector accumulator to zero
    vpxor   %ymm0, %ymm0, %ymm0

.Lvector_loop:
    # Load 8 doubles from x
    vmovupd (%rax), %ymm1          # ymm1 = 8 doubles from memory
    # Square them
    vmulpd  %ymm1, %ymm1, %ymm1   # ymm1 = ymm1 * ymm1
    # Accumulate into the running sum vector
    vaddpd  %ymm1, %ymm0, %ymm0   # ymm0 += ymm1

    # Advance pointer and decrement count
    add     $64, %rax             # 8 doubles * 8 bytes = 64 bytes
    sub     $8, %rdx              # decrement count by 8

    # Check if we have at least 8 more elements
    cmp     $8, %rdx
    jae     .Lvector_loop         # if remaining >= 8, loop again

    # Now handle remaining 0-7 elements
    # First, sum the vector accumulator (8 doubles in ymm0)
    # Reduce ymm0 to a single scalar

    # Get upper 128 bits: use vextractf128
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = upper 4 doubles of the 8

    # Add upper and lower 4 element-wise
    vaddpd  %xmm1, %ymm0, %ymm0   # ymm0 = lower 4 + upper 4 (4 partial sums in lower 128)

    # Now ymm0 has 4 doubles in the lower 128 bits: [a, b, c, d]
    # where a=s0+s4, b=s1+s5, c=s2+s6, d=s3+s7
    # Reduce 4 doubles to a single scalar

    # Step 1: Add [a+c, b+d, c+a, d+b] using vshufpd
    # vshufpd $0x1, %ymm0, %ymm0, %ymm1
    #   This gives: dest[0] = src[2] = c, dest[1] = src[3] = d, dest[2] = src[0] = a, dest[3] = src[1] = b
    #   So ymm1 = [c, d, a, b]
    # Then vaddpd %ymm1, %ymm0, %ymm0 gives [a+c, b+d, c+a, d+b]
    vshufpd $0x1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # Now ymm0 = [a+c, b+d, a+c, b+d]

    # Step 2: Add the two halves to get the total sum
    # vshufpd $0x1, %ymm0, %ymm0, %ymm1 swaps the two 64-bit halves
    # After step 1, ymm0 = [a+c, b+d, a+c, b+d]
    # vshufpd $0x1 gives: dest[0] = src[1] = b+d, dest[1] = src[0] = a+c
    # So ymm1 = [b+d, a+c, ...]
    # vaddpd %ymm1, %ymm0, %ymm0 gives [a+c+b+d, b+d+a+c, ...]
    vshufpd $0x1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # Now ymm0[0] = a+c+b+d = total sum of all 8 squared values

    # Move the scalar result from ymm0[0] to xmm1 (accumulate with existing scalar sum)
    vmovsd  (%ymm0), %xmm1          # xmm1 = ymm0[0] (the total)
    addsd   %xmm1, %xmm2, %xmm2   # xmm2 += total

    # Handle remaining 0-7 elements scalar
    test    %rdx, %rdx
    je      .Ldone_sqrt

.Lscalar_tail:
    vmovsd  (%rax), %xmm1        # load one double
    vmulsd  %xmm1, %xmm1, %xmm1  # square it
    addsd   %xmm1, %xmm2, %xmm2  # accumulate into xmm2
    add     $8, %rax
    dec     %rdx
    jnz     .Lscalar_tail

.Ldone_sqrt:
    vsqrtsd %xmm2, %xmm0, %xmm0  # sqrt, result in %xmm0
    ret

.Lscalar_only:
    # Handle case where n < 8 entirely with scalar
    # xmm2 is already initialized to 0

.Lscalar_loop_body:
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    addsd   %xmm1, %xmm2, %xmm2
    add     $8, %rax
    dec     %rdx
    jnz     .Lscalar_loop_body

.Lscalar_done_sqrt:
    vsqrtsd %xmm2, %xmm0, %xmm0  # sqrt, result in %xmm0
    ret

    .size nrm2, .-nrm2
