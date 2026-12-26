.globl nrm2
.text

nrm2:
    # Function: nrm2(long n, const double *x)
    # Arguments:
    #   rdi = n (long)
    #   rsi = x (pointer to double array)
    #
    # Returns: square root of sum of squares of all elements
    #
    # We use AVX2 for 4-wide vectorized accumulation,
    # and handle the remainder scalar.

    xor     eax, eax               # clear accumulator for vector loop
    vxorpd  ymm0, ymm0, ymm0       # vector accumulator = 0

    # Check if n >= 4 for vector loop
    cmp     rdi, 4
    jl      .scalar_loop_setup     # if n < 4, go scalar

    # Vector loop processing 4 elements at a time
    mov     rcx, rdi               # copy n
    shr     rcx, 2                 # rcx = n / 4 (number of 4-element groups)
    shl     rcx, 2                 # rcx = 4 * (n/4)  (multiple of 4 count)

    xor     rdx, rdx               # index = 0

.vector_loop:
    # Load 4 doubles into ymm1
    vmovupd ymm1, [rsi + rdx*8]
    vmulpd  ymm1, ymm1, ymm1       # square each
    vaddpd  ymm0, ymm0, ymm1       # accumulate
    add     rdx, 4
    cmp     rdx, rcx
    jl      .vector_loop

    # Horizontal sum of ymm0
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1       # add high and low halves
    vhaddpd xmm0, xmm0, xmm0       # horizontal add within 128-bit

    # Now xmm0[0] contains sum of squares of all processed elements

    # If n is not a multiple of 4, handle remainder
    mov     rcx, rdi
    and     rcx, 3                 # remainder = n % 4
    jz      .done                   # if remainder == 0, done

.scalar_loop_setup:
    # If we come here from vector path, we've already summed the vector part
    # xmm0[0] contains partial sum. For scalar-only case, xmm0 = 0.
    # Vector part already summed in xmm0; need to handle remainder
    # Let's compute total sum in xmm0[0]

    # If we came from scalar path directly, xmm0 is zero already.
    # If from vector path, xmm0 holds vector sum.

    # Determine starting index for scalar remainder
    cmp     rdi, 4
    jl      .scalar_only_start      # if n < 4, start at index 0
    mov     rcx, rdi
    shr     rcx, 2
    shl     rcx, 2                  # index = 4 * (n/4)
    jmp     .scalar_loop_entry

.scalar_only_start:
    xor     rcx, rcx                # index = 0

.scalar_loop_entry:
    # At this point:
    #   rcx = starting index for scalar remainder
    #   xmm0[0] = sum from vector part (or 0 if not used)
    cmp     rcx, rdi
    jge     .done

    movsd   xmm1, [rsi + rcx*8]     # load x[i]
    mulsd   xmm1, xmm1              # square
    addsd   xmm0, xmm1              # accumulate
    inc     rcx
    jmp     .scalar_loop_entry

.done:
    # xmm0[0] now contains sum of squares
    sqrtsd  xmm0, xmm0              # square root
    ret

.section .note.GNU-stack,"",@progbits
