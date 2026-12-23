    .text
    .globl dot
    .type dot, @function

# double dot(long n, const double *x, const double *y)
# System V AMD64 calling convention: n in rdi, x in rsi, y in rdx

dot:
    # Scalar result accumulator (will hold the final dot product)
    vxorpd %xmm0, %xmm0, %xmm0          # xmm0 = 0.0

    # Determine how many 4-element chunks we have
    movq %rdi, %rax
    shrq $2, %rax                       # rax = n / 4 (number of full vector chunks)

    testq %rax, %rax
    jz   .Lscalar_loop_start             # if no chunks, go directly to scalar remainder

    # Vector accumulator for 4 doubles at a time
    vxorpd %ymm2, %ymm2, %ymm2          # ymm2 = 0.0

.Lvector_loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm0               # ymm0 = x[i..i+3]
    vmovupd (%rdx), %ymm1               # ymm1 = y[i..i+3]

    # Multiply and accumulate
    vmulpd %ymm1, %ymm0, %ymm0          # ymm0 = x[i..i+3] * y[i..i+3]
    vaddpd %ymm0, %ymm2, %ymm2          # ymm2 += ymm0

    # Advance pointers by 32 bytes (4 doubles)
    addq $32, %rsi
    addq $32, %rdx

    decq %rax
    jnz  .Lvector_loop

    # Reduce the 256-bit vector sum in ymm2 to a scalar in xmm1 and add to result
    # Swap the two 128-bit lanes: ymm0 = [high lane of ymm2, low lane of ymm2]
    vperm2f128 $1, %ymm2, %ymm2, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2          # ymm2 = [low+high, high+low]

    # Horizontal add within each 128-bit lane -> all elements hold the total.
    vhaddpd %ymm2, %ymm2, %ymm2
    vmovsd %xmm2, %xmm1                 # xmm1 = low 64 bits of ymm2 (total)
    vaddsd %xmm1, %xmm0, %xmm0          # result += vector partial sum

.Lscalar_loop_start:
    # Remainder: n % 4
    movq %rdi, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz   .Ldone

.Lscalar_loop:
    vmovsd (%rsi), %xmm1                # load scalar x[i]
    vmulsd (%rdx), %xmm1, %xmm1        # multiply with y[i]
    vaddsd %xmm1, %xmm0, %xmm0        # accumulate into result

    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz  .Lscalar_loop

.Ldone:
    ret
.size dot, .-dot
