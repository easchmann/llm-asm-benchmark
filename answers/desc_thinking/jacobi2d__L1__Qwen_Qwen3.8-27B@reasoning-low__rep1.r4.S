	.text
	.globl jacobi2d
	.type jacobi2d, @function

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    // Save arguments into callee-saved registers
    movq    %rdx, %r12            // r12 = A
    movq    %rcx, %r13            // r13 = B
    movq    %rsi, %r14            // r14 = n
    movq    %rdi, %rsi            // rsi = tsteps

    // r15 = row stride in bytes = n * 8
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %r15

    // rbx = number of full 4-wide AVX2 chunks per row = (n-2) / 4
    leaq    -2(%r14), %rax
    shrq    $2, %rax
    movq    %rax, %rbx

    // r9 = n - 2 (last interior index)
    leaq    -2(%r14), %r9

    // Load 0.2 into ymm15 (all 4 lanes)
    movq    $0x3FC999999999999A, %rax
    movq    %rax, (%rsp)
    vbroadcastsd (%rsp), %ymm15

tsteps_loop:
    // ================================================================
    // PASS 1: B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
    // ================================================================
    movl    $1, %r8d              // i = 1

row1:
    movq    %r8, %rdx
    imulq   %r15, %rdx            // rdx = i * row_stride
    leaq    8(%r12, %rdx), %rax   // rax = &A[i][1]
    leaq    8(%r13, %rdx), %rdi   // rdi = &B[i][1]

    movq    %rax, %r10
    subq    %r15, %r10            // r10 = &A[i-1][1]
    movq    %rax, %r11
    addq    %r15, %r11            // r11 = &A[i+1][1]

    // Compute scalar remainder count first
    movq    %rbx, %rdx
    shlq    $2, %rdx              // rdx = 4 * rbx
    movq    %r9, %rcx
    subq    %rdx, %rcx            // rcx = (n-2) - 4*rbx = remainder

    // Full AVX2 chunks
    movq    %rbx, %rdx
    testq   %rdx, %rdx
    jz      scalar1

chunk1:
    vmovupd (%r10), %ymm0         // A[i-1][j..j+3]
    vmovupd -8(%rax), %ymm1       // A[i][j-1..j+2]
    vmovupd (%rax), %ymm2         // A[i][j..j+3]
    vmovupd 8(%rax), %ymm3        // A[i][j+1..j+4]
    vmovupd (%r11), %ymm4         // A[i+1][j..j+3]

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%rdi)

    addq    $32, %r10
    addq    $32, %rax
    addq    $32, %r11
    addq    $32, %rdi
    decq    %rdx
    jnz     chunk1

scalar1:
    testq   %rcx, %rcx
    jz      row1_done

    movsd   (%r10), %xmm0         // A[i-1][j]
    movsd   -8(%rax), %xmm1       // A[i][j-1]
    movsd   (%rax), %xmm2         // A[i][j]
    movsd   8(%rax), %xmm3        // A[i][j+1]
    movsd   (%r11), %xmm4         // A[i+1][j]

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0

    movsd   %xmm0, (%rdi)

    addq    $8, %r10
    addq    $8, %rax
    addq    $8, %r11
    addq    $8, %rdi
    decq    %rcx
    jnz     scalar1

row1_done:
    incq    %r8
    cmpq    %r9, %r8
    jle     row1

    // ================================================================
    // PASS 2: A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
    // ================================================================
    movl    $1, %r8d              // i = 1

row2:
    movq    %r8, %rdx
    imulq   %r15, %rdx            // rdx = i * row_stride
    leaq    8(%r13, %rdx), %rax   // rax = &B[i][1]
    leaq    8(%r12, %rdx), %rdi   // rdi = &A[i][1]

    movq    %rax, %r10
    subq    %r15, %r10            // r10 = &B[i-1][1]
    movq    %rax, %r11
    addq    %r15, %r11            // r11 = &B[i+1][1]

    // Compute scalar remainder count first
    movq    %rbx, %rdx
    shlq    $2, %rdx              // rdx = 4 * rbx
    movq    %r9, %rcx
    subq    %rdx, %rcx            // rcx = (n-2) - 4*rbx = remainder

    // Full AVX2 chunks
    movq    %rbx, %rdx
    testq   %rdx, %rdx
    jz      scalar2

chunk2:
    vmovupd (%r10), %ymm0         // B[i-1][j..j+3]
    vmovupd -8(%rax), %ymm1       // B[i][j-1..j+2]
    vmovupd (%rax), %ymm2         // B[i][j..j+3]
    vmovupd 8(%rax), %ymm3        // B[i][j+1..j+4]
    vmovupd (%r11), %ymm4         // B[i+1][j..j+3]

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%rdi)

    addq    $32, %r10
    addq    $32, %rax
    addq    $32, %r11
    addq    $32, %rdi
    decq    %rdx
    jnz     chunk2

scalar2:
    testq   %rcx, %rcx
    jz      row2_done

    movsd   (%r10), %xmm0         // B[i-1][j]
    movsd   -8(%rax), %xmm1       // B[i][j-1]
    movsd   (%rax), %xmm2         // B[i][j]
    movsd   8(%rax), %xmm3        // B[i][j+1]
    movsd   (%r11), %xmm4         // B[i+1][j]

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0

    movsd   %xmm0, (%rdi)

    addq    $8, %r10
    addq    $8, %rax
    addq    $8, %r11
    addq    $8, %rdi
    decq    %rcx
    jnz     scalar2

row2_done:
    incq    %r8
    cmpq    %r9, %r8
    jle     row2

    // Decrement tsteps and loop
    decq    %rsi
    jnz     tsteps_loop

    // Epilogue
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
