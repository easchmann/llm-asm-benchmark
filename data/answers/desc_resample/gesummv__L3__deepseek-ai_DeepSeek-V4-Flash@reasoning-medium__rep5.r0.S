.text
.globl gesummv
.type gesummv, @function

// void gesummv(long n, double alpha, double beta, const double *A,
//              const double *B, double *tmp, const double *x, double *y)

gesummv:
    // Save callee-saved registers
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Move arguments to non-volatile registers
    movq %rdi, %r15          // r15 = n
    movq %rdi, %r14          // r14 = n
    shlq $3, %r14            // r14 = n * 8 (row stride in bytes)
    movq %rsi, %r12          // r12 = A
    movq %rdx, %r13          // r13 = B
    // x and y are already in r8 and r9

    xorl %r10d, %r10d        // i = 0

.Lrow_loop:
    cmpq %r15, %r10
    jge .Lend

    xorl %r11d, %r11d        // j = 0
    vxorpd %xmm2, %xmm2, %xmm2   // sumA = 0
    vxorpd %xmm3, %xmm3, %xmm3   // sumB = 0

    // Check if at least 4 elements remain
    movq %r15, %rax
    subq %r11, %rax
    cmpq $4, %rax
    jl .Lscalar_tail

    // Vector accumulators
    vxorpd %ymm6, %ymm6, %ymm6
    vxorpd %ymm7, %ymm7, %ymm7

.Lvec_loop:
    // Load 4 elements from A, B, and x
    vmovupd (%r12,%r11,8), %ymm0   // A[i][j..j+3]
    vmovupd (%r13,%r11,8), %ymm1   // B[i][j..j+3]
    vmovupd (%r8,%r11,8), %ymm2    // x[j..j+3]

    // accA += A * x
    vmulpd  %ymm0, %ymm2, %ymm0
    vaddpd  %ymm0, %ymm6, %ymm6
    // accB += B * x
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm7, %ymm7

    addq $4, %r11
    movq %r15, %rax
    subq %r11, %rax
    cmpq $4, %rax
    jge .Lvec_loop

    // Reduce accA (ymm6) to scalar and add to sumA
    vextractf128 $1, %ymm6, %xmm4
    vaddpd     %xmm6, %xmm4, %xmm4
    vhaddpd    %xmm4, %xmm4, %xmm4
    vaddsd     %xmm4, %xmm2, %xmm2

    // Reduce accB (ymm7) to scalar and add to sumB
    vextractf128 $1, %ymm7, %xmm5
    vaddpd     %xmm7, %xmm5, %xmm5
    vhaddpd    %xmm5, %xmm5, %xmm5
    vaddsd     %xmm5, %xmm3, %xmm3

.Lscalar_tail:
    cmpq %r15, %r11
    jge .Ltail_done

    // sumA += A[i][j] * x[j]
    vmovsd (%r12,%r11,8), %xmm4
    vmovsd (%r8,%r11,8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2

    // sumB += B[i][j] * x[j]
    vmovsd (%r13,%r11,8), %xmm4
    vmovsd (%r8,%r11,8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3

    incq %r11
    jmp .Lscalar_tail

.Ltail_done:
    // y[i] = alpha * sumA + beta * sumB
    vmulsd %xmm0, %xmm2, %xmm4   // alpha * sumA
    vmulsd %xmm1, %xmm3, %xmm5   // beta * sumB
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r9,%r10,8)

    // Move to next row
    incq %r10
    addq %r14, %r12   // A += n * 8
    addq %r14, %r13   // B += n * 8
    jmp .Lrow_loop

.Lend:
    // Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret

.size gesummv, .-gesummv
