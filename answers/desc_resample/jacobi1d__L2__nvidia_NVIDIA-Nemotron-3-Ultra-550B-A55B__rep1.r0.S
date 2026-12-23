.section .rodata
.align 8
one_third:
    .double 0.33333333333333331   // 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
.align 16

.macro STENCIL
    // Inputs: rdi = in_ptr, rsi = out_ptr, rcx = count (n-2)
    // Uses: r8, r9, rax, rcx, ymm0-ymm3, xmm0, xmm1
    lea    8(%rdi), %r8          // cur_in  = in_ptr + 8 (element 1)
    lea    8(%rsi), %r9          // cur_out = out_ptr + 8
    mov    %rcx, %rax
    shr    $2, %rax              // vector_count = count / 4
    and    $3, %rcx              // rcx = count % 4 (remainder)
    test   %rax, %rax
    jz     1f                    // skip vector loop if no full vectors

3:  // vector loop top
    vmovupd (%r8), %ymm2         // load in[i]   (4 elements)
    vmovupd -8(%r8), %ymm1       // load in[i-1]
    vmovupd 8(%r8), %ymm3        // load in[i+1]
    vaddpd  %ymm2, %ymm1
    vaddpd  %ymm3, %ymm1
    vmulpd  %ymm0, %ymm1         // multiply by 1/3
    vmovupd %ymm1, (%r9)         // store to out[i]
    add     $32, %r8
    add     $32, %r9
    dec     %rax
    jnz     3b

1:  // remainder handling
    test   %rcx, %rcx
    jz     2f

4:  // scalar loop top
    vmovsd  -8(%r8), %xmm1       // in[i-1]
    vaddsd  (%r8), %xmm1         // + in[i]
    vaddsd  8(%r8), %xmm1        // + in[i+1]
    vmulsd  %xmm0, %xmm1         // * 1/3
    vmovsd  %xmm1, (%r9)         // store out[i]
    add     $8, %r8
    add     $8, %r9
    dec     %rcx
    jnz     4b

2:
.endm

jacobi1d:
    // Save callee-saved registers
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    // Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov    %rdi, %r15            // tsteps
    mov    %rsi, %r14            // n
    mov    %rdx, %r13            // A
    mov    %rcx, %r12            // B

    // Compute n-2
    mov    %r14, %r10
    sub    $2, %r10              // r10 = n-2

    // Load constant 1/3 into ymm0 (broadcast to all 4 lanes)
    vmovsd one_third(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

.outer_loop:
    // Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    mov    %r13, %rdi            // in = A
    mov    %r12, %rsi            // out = B
    mov    %r10, %rcx            // count = n-2
    STENCIL

    // Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    mov    %r12, %rdi            // in = B
    mov    %r13, %rsi            // out = A
    mov    %r10, %rcx            // count = n-2
    STENCIL

    dec    %r15
    jnz    .outer_loop

.done:
    // Restore callee-saved registers
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    ret

.size jacobi1d, .-jacobi1d
