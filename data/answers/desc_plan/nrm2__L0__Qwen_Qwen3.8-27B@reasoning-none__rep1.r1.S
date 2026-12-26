    .file   "nrm2.s"
    .globl  nrm2
    .type   nrm2, @function

    .section .text
nrm2:
    # Arguments (System V AMD64 ABI):
    #   rdi = n
    #   rsi = x
    # Return value in xmm0

    # Prologue: save callee-saved registers we use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13      # r13 = n
    movq    %rsi, %rbx      # rbx = x (base pointer)

    # Initialize accumulator to 0.0
    xorps   %xmm0, %xmm0

    # If n <= 0, just return 0.0 (sqrt(0))
    cmpq    $0, %r13
    jle     1f

    # r14 = current pointer, r15 = end pointer
    movq    %rbx, %r14
    leaq    (%rbx, %r13, 8), %r15   # r15 = x + n*8

    # Vectorized main loop: process 4 doubles at a time (32 bytes)
    # Loop while r14 + 32 <= r15, i.e., at least 4 elements remain
3:  subq    %r14, %r15          # r15 = r15 - r14 (remaining bytes)
    cmpq    $32, %r15           # check if at least 4 elements (32 bytes) remain
    jb      2f                  # if less than 32 bytes, skip vector loop

    vmovupd (%r14), %ymm1       # load 4 doubles
    vmulpd  %ymm1, %ymm1, %ymm1 # square them
    # Add lower 128 bits (in xmm1) to accumulator
    vaddpd  %xmm0, %xmm0, %xmm1
    # Extract upper 128 bits and add
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm0, %xmm0, %xmm2
    # Advance pointer by 32
    addq    $32, %r14
    # Re-adjust r15 to be the end pointer again
    leaq    (%rbx, %r13, 8), %r15
    jmp     3b

2:  # Scalar tail loop for remaining 0-3 elements
    cmplq   %r15, %r14
    jae     1f

4:  movsd   (%r14), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm0, %xmm1
    addq    $8, %r14
    cmplq   %r15, %r14
    jl      4b

1:  # Compute sqrt of the sum
    sqrtsd  %xmm0, %xmm0

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   nrm2, .-nrm2
