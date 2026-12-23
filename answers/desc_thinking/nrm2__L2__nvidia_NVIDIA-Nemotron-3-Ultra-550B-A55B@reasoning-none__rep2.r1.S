.section .text
.balign 32
.globl nrm2
.type nrm2, @function

# double nrm2(long n, const double *x)
# n in %rdi, x in %rsi
# Returns Euclidean norm in %xmm0
nrm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Initialize accumulators (4 YMM registers)
    vxorpd %ymm0, %ymm0, %ymm0    # sum0
    vxorpd %ymm1, %ymm1, %ymm1    # sum1
    vxorpd %ymm2, %ymm2, %ymm2    # sum2
    vxorpd %ymm3, %ymm3, %ymm3    # sum3

    movq %rdi, %rbx               # n (remaining count)
    movq %rsi, %r12               # x pointer (current pointer)
    testq %rbx, %rbx
    jle .L_finalize               # n <= 0 (though spec says n >= 1)

    # Align pointer to 32-byte boundary for aligned loads
    movq %r12, %rax
    andq $31, %rax                # rax = misalignment in bytes (0-31)
    testq %rax, %rax
    jz .L_aligned_loop_start

    # Scalar prologue to align destination
    # Calculate bytes to add to reach next 32-byte boundary
    negq %rax
    addq $32, %rax                # rax = bytes to add (1-32)
    shrq $3, %rax                 # rax = number of doubles to process (1-4)
    # Clamp to remaining n
    cmpq %rbx, %rax
    cmovg %rbx, %rax              # rax = min(rax, n)
    movq %rax, %r13               # Save loop count in r13
    testq %rax, %rax
    jz .L_aligned_loop_start

.L_prologue_loop:
    vmovsd (%r12), %xmm4
    vmulsd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0    # accumulate in low qword of ymm0
    addq $8, %r12
    decq %r13
    jnz .L_prologue_loop
    subq %rax, %rbx               # Decrement n by processed count (rax holds original count)

.L_aligned_loop_start:
    cmpq $16, %rbx
    jl .L_tail_vector

.L_vector_loop:
    # Load 4 YMM registers (16 doubles)
    vmovapd (%r12), %ymm4
    vmovapd 32(%r12), %ymm5
    vmovapd 64(%r12), %ymm6
    vmovapd 96(%r12), %ymm7

    # Square
    vmulpd %ymm4, %ymm4, %ymm4
    vmulpd %ymm5, %ymm5, %ymm5
    vmulpd %ymm6, %ymm6, %ymm6
    vmulpd %ymm7, %ymm7, %ymm7

    # Accumulate
    vaddpd %ymm4, %ymm0, %ymm0
    vaddpd %ymm5, %ymm1, %ymm1
    vaddpd %ymm6, %ymm2, %ymm2
    vaddpd %ymm7, %ymm3, %ymm3

    addq $128, %r12               # 16 * 8 bytes
    subq $16, %rbx
    cmpq $16, %rbx
    jge .L_vector_loop

.L_tail_vector:
    # Process remaining 8 doubles (1 YMM) chunks
    cmpq $8, %rbx
    jl .L_tail_scalar

.L_vector_tail_loop:
    vmovapd (%r12), %ymm4
    vmulpd %ymm4, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    addq $64, %r12
    subq $8, %rbx
    cmpq $8, %rbx
    jge .L_vector_tail_loop

.L_tail_scalar:
    # Process remaining 1-7 doubles
    testq %rbx, %rbx
    jz .L_finalize

.L_scalar_loop:
    vmovsd (%r12), %xmm4
    vmulsd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0
    addq $8, %r12
    decq %rbx
    jnz .L_scalar_loop

.L_finalize:
    # Horizontal sum of 4 YMM accumulators (ymm0, ymm1, ymm2, ymm3)
    # Sum ymm1, ymm2, ymm3 into ymm0
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

    # Horizontal sum within ymm0 (4 doubles)
    # Extract high 128 bits to xmm1
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0    # Sum high and low 128 bits (2 doubles each)

    # Horizontal sum within xmm0 (2 doubles)
    vmovapd %xmm0, %xmm1
    vunpckhpd %xmm0, %xmm1, %xmm1 # Move high qword to low qword of xmm1
    vaddsd %xmm1, %xmm0, %xmm0    # Scalar add low qwords

    # Square root
    vsqrtsd %xmm0, %xmm0, %xmm0

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size nrm2, .-nrm2
