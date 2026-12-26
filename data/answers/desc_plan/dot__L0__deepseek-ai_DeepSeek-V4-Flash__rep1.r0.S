.globl dot
.text

dot:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Setup
    movq %rdi, %r8              # r8 = n (original)
    movq %r8, %rax
    shrq $2, %rax               # rax = number of vector iterations (n/4)
    movq %rax, %r14             # r14 = vector iteration count
    movq %r8, %r9
    andq $3, %r9                # r9 = remainder (n mod 4)
    movq %r9, %r15              # r15 = remainder count

    # Initialize accumulators
    vxorps %ymm0, %ymm0, %ymm0  # vector accumulator = 0
    vxorps %xmm3, %xmm3, %xmm3  # scalar accumulator for remainder = 0

    # Check if vector loop is needed
    testq %r14, %r14
    jz .Lremainder

    # Vector loop setup
    movq $0, %rbx               # loop index
    movq %rsi, %r12             # r12 = current x pointer
    movq %rdx, %r13             # r13 = current y pointer

.Lvector_loop:
    vmovupd (%r12), %ymm1       # load 4 doubles from x
    vmovupd (%r13), %ymm2       # load 4 doubles from y
    vmulpd %ymm1, %ymm2, %ymm1  # multiply element-wise
    vaddpd %ymm1, %ymm0, %ymm0  # accumulate

    addq $32, %r12              # advance x pointer by 4 doubles (32 bytes)
    addq $32, %r13              # advance y pointer by 4 doubles (32 bytes)
    incq %rbx
    cmpq %r14, %rbx
    jl .Lvector_loop

.Lremainder:
    # Scalar loop for remainder (0 to 3 elements)
    testq %r15, %r15
    jz .Lreduce

    movq $0, %rcx               # remainder loop index
    # r12 already points to the correct position (after vector loop) or start if no vector loop
    # But if vector loop didn't run, r12/r13 are not set. Set them if needed.
    cmpq $0, %r14
    jne .Lscalar_loop_start
    movq %rsi, %r12             # r12 = start of x
    movq %rdx, %r13             # r13 = start of y

.Lscalar_loop_start:
    # r12/r13 point to correct position because:
    # - If vector loop ran, they're already advanced
    # - If not (n<4), we set them above

.Lscalar_loop:
    vmovsd (%r12), %xmm1        # load one double from x
    vmovsd (%r13), %xmm2        # load one double from y
    vmulsd %xmm1, %xmm2, %xmm1  # multiply
    vaddsd %xmm1, %xmm3, %xmm3  # accumulate in scalar

    addq $8, %r12               # advance x by 8 bytes
    addq $8, %r13               # advance y by 8 bytes
    incq %rcx
    cmpq %r15, %rcx
    jl .Lscalar_loop

.Lreduce:
    # Reduce vector accumulator (ymm0) to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1   # extract upper 128 bits
    vaddpd %xmm1, %xmm0, %xmm0     # add lower+upper halves [s0+s2, s1+s3]

    # Now xmm0 = [a, b] where a = s0+s2, b = s1+s3
    vunpckhpd %xmm0, %xmm0, %xmm1  # xmm1 = [b, b]
    vaddsd %xmm1, %xmm0, %xmm0     # xmm0 = [a+b, ...] low64 = a+b

    # Add scalar remainder accumulator if any
    vaddsd %xmm3, %xmm0, %xmm0     # add remainder sum

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    ret
