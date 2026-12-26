/* gesummv: computes tmp[i] = sum_j A[i][j]*x[j], then y[i] = alpha*tmp[i] + beta*sum_j B[i][j]*x[j] */
    .text
    .globl  gesummv

gesummv:
    // Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Preserve alpha and beta in registers we won't clobber
    vmovapd %xmm0, %xmm14      // alpha
    vmovapd %xmm1, %xmm15      // beta

    // Move arguments to callee-saved registers
    movq    %rdi, %r12         // n
    movq    %rsi, %r13         // A
    movq    %rdx, %r14         // B
    movq    %rcx, %r15         // tmp
    movq    %r8,  %rbx         // x
    movq    %r9,  %rbp         // y

    xorq    %r11, %r11         // i = 0

.Louter_loop:
    cmpq    %r12, %r11
    jge     .Louter_done

    // Compute row offsets and pointers
    movq    %r11, %rax
    imulq   %r12, %rax         // i * n
    leaq    (%r13,%rax,8), %r8 // A_row
    leaq    (%r14,%rax,8), %r9 // B_row
    leaq    (%r15,%r11,8), %r10 // &tmp[i]

    // Zero accumulators (4‑double vectors)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    // Vector end: largest multiple of 4 ≤ n
    movq    %r12, %rdx
    andq    $-4, %rdx          // rdx = n & ~3
    xorq    %rcx, %rcx         // j = 0

.Lvec_loop:
    cmpq    %rdx, %rcx
    jge     .Lvec_done

    // Process 4 columns at once
    vmovupd (%r8,%rcx,8), %ymm2   // A[i][j..j+3]
    vmovupd (%r9,%rcx,8), %ymm3   // B[i][j..j+3]
    vmovupd (%rbx,%rcx,8), %ymm4   // x[j..j+3]

    vmulpd  %ymm2, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0   // accA += A*x

    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1   // accB += B*x

    addq    $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    // Scalar tail (any remaining columns)
    cmpq    %r12, %rcx
    jge     .Lscalar_done

.Lscalar_loop:
    movsd   (%r8,%rcx,8), %xmm2
    movsd   (%r9,%rcx,8), %xmm3
    movsd   (%rbx,%rcx,8), %xmm4

    mulsd   %xmm4, %xmm2
    mulsd   %xmm4, %xmm3
    addsd   %xmm2, %xmm0         // add to low lane of accA
    addsd   %xmm3, %xmm1         // add to low lane of accB

    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lscalar_loop

.Lscalar_done:
    // Reduce YMM accumulators to single doubles
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   // xmm0[0] = sumA

    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   // xmm1[0] = sumB

    // tmp[i] = sumA
    movsd   %xmm0, (%r10)

    // y[i] = alpha * sumA + beta * sumB
    movsd   %xmm14, %xmm2
    mulsd   %xmm0, %xmm2          // alpha * sumA
    movsd   %xmm15, %xmm3
    mulsd   %xmm1, %xmm3          // beta * sumB
    addsd   %xmm3, %xmm2

    // store to y[i]
    leaq    (%rbp,%r11,8), %rcx
    movsd   %xmm2, (%rcx)

    incq    %r11
    jmp     .Louter_loop

.Louter_done:
    // Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
