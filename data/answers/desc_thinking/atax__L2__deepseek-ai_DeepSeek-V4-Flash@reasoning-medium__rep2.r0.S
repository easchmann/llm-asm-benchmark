/*
 * atax: y = A^T (A x)
 * A is m x n row-major, x and y length n, tmp length m.
 * Uses AVX2 for vectorization.
 */
    .text
    .globl atax
    .type atax, @function

atax:
    // Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    // Load arguments into callee-saved registers
    mov %rdi, %r12      // m
    mov %rsi, %r13      // n
    mov %rdx, %r14      // A
    mov %rcx, %r15      // x
    mov %r8, %rbx       // y
    mov %r9, %rbp       // tmp

    // r11 = n * 8 (byte stride for one row)
    mov %r13, %r11
    shl $3, %r11

    // ------------------------------------------------------------
    // Step 1: tmp = A * x
    // for i = 0..m-1:
    //   tmp[i] = sum_j A[i*n+j] * x[j]
    // ------------------------------------------------------------
    xor %r10, %r10          // i = 0
.Lrow_loop:
    cmp %r12, %r10
    jge .Lstep1_done

    // r8 = address of A[i][0]
    mov %r14, %r8
    mov %r10, %rax
    imul %r11, %rax
    add %rax, %r8

    // ymm0 = 0.0 (vector accumulator)
    vxorpd %ymm0, %ymm0, %ymm0

    // If n < 4, skip vector loop
    cmp $4, %r13
    jl .Lrow_scalar_only

    // Vector loop over j, 4 elements at a time
    xor %r9, %r9            // j = 0
    lea -3(%r13), %rax      // last index for 4-wide
.Lrow_vec_loop:
    vmovupd (%r8, %r9, 8), %ymm1   // A[i][j:j+3]
    vmovupd (%r15, %r9, 8), %ymm2   // x[j:j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add $4, %r9
    cmp %r9, %rax
    jge .Lrow_vec_loop

    // Reduce ymm0 to scalar in xmm0 (horizontal sum)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    // Scalar remainder (j..n-1)
    cmp %r13, %r9
    jge .Lrow_store
    jmp .Lrow_scalar_loop

.Lrow_scalar_only:
    // n < 4, reduce zero and run scalar loop from j=0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    xor %r9, %r9

.Lrow_scalar_loop:
    vmovsd (%r8, %r9, 8), %xmm1
    vmovsd (%r15, %r9, 8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %r9
    cmp %r13, %r9
    jl .Lrow_scalar_loop

.Lrow_store:
    movsd %xmm0, (%rbp, %r10, 8)   // tmp[i] = result
    inc %r10
    jmp .Lrow_loop

.Lstep1_done:

    // ------------------------------------------------------------
    // Step 2: y = A^T * tmp
    // First zero y
    // ------------------------------------------------------------
    vxorpd %ymm0, %ymm0, %ymm0
    xor %r9, %r9
    cmp $4, %r13
    jl .Lzero_scalar
    lea -3(%r13), %rax
.Lzero_vec_loop:
    vmovupd %ymm0, (%rbx, %r9, 8)
    add $4, %r9
    cmp %r9, %rax
    jge .Lzero_vec_loop

.Lzero_scalar:
    cmp %r13, %r9
    jge .Lzero_done
.Lzero_scalar_loop:
    movsd %xmm0, (%rbx, %r9, 8)
    inc %r9
    cmp %r13, %r9
    jl .Lzero_scalar_loop
.Lzero_done:

    // ------------------------------------------------------------
    // Now compute: for i = 0..m-1:
    //   y[j] += tmp[i] * A[i*n+j]   for all j
    // ------------------------------------------------------------
    xor %r10, %r10          // i = 0
.Lcol_loop:
    cmp %r12, %r10
    jge .Ldone

    // Load tmp[i] and broadcast to ymm1
    movsd (%rbp, %r10, 8), %xmm0
    vbroadcastsd %xmm0, %ymm1

    // r8 = address of A[i][0]
    mov %r14, %r8
    mov %r10, %rax
    imul %r11, %rax
    add %rax, %r8

    // If n < 4, skip vector loop
    cmp $4, %r13
    jl .Lcol_scalar_only

    // Vector loop over j, 4 elements at a time
    xor %r9, %r9            // j = 0
    lea -3(%r13), %rax
.Lcol_vec_loop:
    vmovupd (%rbx, %r9, 8), %ymm2   // y[j:j+3]
    vmovupd (%r8, %r9, 8), %ymm3     // A[i][j:j+3]
    vmulpd  %ymm1, %ymm3, %ymm3      // tmp[i] * A
    vaddpd  %ymm3, %ymm2, %ymm2      // y +=
    vmovupd %ymm2, (%rbx, %r9, 8)
    add $4, %r9
    cmp %r9, %rax
    jge .Lcol_vec_loop

    // Scalar remainder
    cmp %r13, %r9
    jge .Lcol_i_done
    jmp .Lcol_scalar_loop

.Lcol_scalar_only:
    xor %r9, %r9

.Lcol_scalar_loop:
    movsd (%rbx, %r9, 8), %xmm2
    movsd (%r8, %r9, 8), %xmm3
    mulsd %xmm0, %xmm3        // tmp[i] * A[i][j]
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rbx, %r9, 8)
    inc %r9
    cmp %r13, %r9
    jl .Lcol_scalar_loop

.Lcol_i_done:
    inc %r10
    jmp .Lcol_loop

.Ldone:
    // Clean up and return
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
