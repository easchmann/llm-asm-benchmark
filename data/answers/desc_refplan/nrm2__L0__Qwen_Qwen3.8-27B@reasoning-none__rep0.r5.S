    .file   "nrm2.s"
    .globl  nrm2
    .type   nrm2, @function

    .text
    .p2align 4

nrm2:
    # rdi = n, rsi = x
    # Return value in xmm0

    # Save n in a caller-saved register
    mov     %rdi, %rcx          # rcx = n (caller-saved, can use freely)

    # Clear vector accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # Compute number of 4-element groups
    # rax = n & ~3 (largest multiple of 4 <= n)
    mov     %rcx, %rax
    and     $-4, %rax           # rax = n - (n & 3)

    # Vector loop: process 4 doubles per iteration
    # Loop while rax > 0, decrementing by 4 each time
    # Use rax as a counter in units of elements (multiples of 4)

1:  test    %rax, %rax
    jle     2f

    vmovupd (%rsi), %ymm1       # load 4 doubles into ymm1
    vmulpd  %ymm1, %ymm1, %ymm1 # square each
    vaddpd  %ymm1, %ymm0, %ymm0 # accumulate

    addq    $32, %rsi           # advance pointer by 4*8 = 32 bytes
    subq    $4, %rax            # decrease counter by 4
    jmp     1b

2:  # Reduce ymm0 to scalar in xmm0
    # Extract upper 128 bits of ymm0 into xmm1
    vextractf128 $1, %ymm0, %xmm1
    # Add lower and upper 128-bit halves
    vaddpd  %xmm1, %xmm0, %xmm0
    # Now xmm0 has two lanes: [d0+d2, d1+d3]
    # Take upper 64 bits and add to lower 64 bits
    movhlps %xmm0, %xmm1        # xmm1 = [d1+d3, d1+d3]
    vaddsd  %xmm1, %xmm0, %xmm0 # xmm0 = d0+d2+d1+d3

    # Scalar tail: remaining elements = n & 3
    # rsi already points to the next element after the vector part
    # Compute remaining count using caller-saved register
    mov     %rcx, %rcx
    and     $3, %rcx            # rcx = n & 3 (reuse rcx, it's caller-saved)

    # Scalar loop for remaining elements
3:  test    %rcx, %rcx
    jz      4f

    vmovsd  (%rsi), %xmm1       # load one double
    vmulsd  %xmm1, %xmm1, %xmm1 # square it
    vaddsd  %xmm1, %xmm0, %xmm0 # accumulate
    addq    $8, %rsi            # advance pointer
    decq    %rcx
    jmp     3b

4:  # Take the square root of the result
    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper

    ret

    .size   nrm2, .-nrm2
