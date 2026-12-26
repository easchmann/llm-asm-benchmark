    .text
    .globl scal
    .type scal, @function

# void scal(long n, double a, double *x)
#   n   -> %rdi
#   a   -> %xmm0
#   x   -> %rsi
scal:
    # Save callee-saved registers we might use
    pushq %rbx
    pushq %rbp

    # Check for small n (n < 4) - simple scalar loop
    cmpq $4, %rdi
    jl  .Lscalar_loop

    # For larger n, use AVX vectorized loop
    # Process 4 doubles at a time (32 bytes = 256 bits)
    movq %rdi, %rax
    shrq $2, %rax          # number of 4-element chunks
    movq %rdi, %rcx
    andq $3, %rcx          # remainder (n % 4)

    # Broadcast scalar 'a' to a 256-bit vector
    vbroadcastsd %xmm0, %ymm1

    # Main vectorized loop
.Lvector_loop:
    testq %rax, %rax
    jz   .Lvector_done

    vmovupd (%rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq $32, %rsi
    decq %rax
    jmp  .Lvector_loop

.Lvector_done:
    # Handle remainder with scalar loop
    movq %rcx, %rdi
    jmp  .Lscalar_loop

# Scalar loop for small n or remainder
.Lscalar_loop:
    testq %rdi, %rdi
    jz   .Ldone

    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)
    addq $8, %rsi
    decq %rdi
    jmp  .Lscalar_loop

.Ldone:
    # Restore callee-saved registers
    popq %rbp
    popq %rbx
    vzeroupper          # clear upper bits of ymm registers for compatibility
    ret

    .size scal, .-scal
