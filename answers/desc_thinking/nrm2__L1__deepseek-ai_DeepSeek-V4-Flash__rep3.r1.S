.globl nrm2
.text

nrm2:
    # Function: nrm2(long n, const double *x)
    # Arguments:
    #   rdi = n (long)
    #   rsi = x (pointer to double array)
    #
    # Returns: sqrt(sum of squares)
    #
    # Uses AVX2 for 4-wide vectorization, scalar tail.

    xorl    %eax, %eax               # clear low 32 bits (for later use)
    vxorpd  %ymm0, %ymm0, %ymm0      # vector accumulator = 0

    # Check if we can do vector loop
    cmpq    $4, %rdi
    jl      .scalar_only             # if n < 4, go scalar

    # Vector loop for 4 doubles at a time
    movq    %rdi, %rcx
    shrq    $2, %rcx                 # rcx = n / 4
    shlq    $2, %rcx                 # rcx = 4 * (n/4)  => multiple of 4 count

    xorl    %edx, %edx               # index = 0

.vector_loop:
    vmovupd (%rsi,%rdx,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1      # square each element
    vaddpd  %ymm1, %ymm0, %ymm0      # accumulate
    addq    $4, %rdx
    cmpq    %rcx, %rdx
    jl      .vector_loop

    # Horizontal sum of ymm0 -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0      # add high and low halves
    vhaddpd %xmm0, %xmm0, %xmm0      # horizontal add

    # Now xmm0[0] = sum of squares for vector part

    # Check remainder
    movq    %rdi, %rcx
    andq    $3, %rcx                 # remainder = n % 4
    jz      .done                    # if no remainder, done

    # Handle scalar remainder
    movq    %rdi, %rcx
    shrq    $2, %rcx
    shlq    $2, %rcx                 # starting index for remainder
    jmp     .scalar_loop_entry

.scalar_only:
    # n < 4, start at index 0, xmm0 already zero
    xorl    %ecx, %ecx               # index = 0

.scalar_loop_entry:
    cmpq    %rdi, %rcx
    jge     .done

    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1             # square
    addsd   %xmm1, %xmm0             # accumulate
    incq    %rcx
    jmp     .scalar_loop_entry

.done:
    sqrtsd  %xmm0, %xmm0             # sqrt
    ret

.section .note.GNU-stack,"",@progbits
