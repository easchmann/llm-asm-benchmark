.section .text
.globl bicg
.type bicg, @function
bicg:
    // Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Load 7th argument (r) from stack
    // After 5 pushes, original 7th arg at 8(%rsp) is now at 48(%rsp)
    movq    48(%rsp), %r10          // r10 = r

    // rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p

    // Compute m4 = m & ~3 (multiple of 4)
    movq    %rdi, %r12
    andq    $-4, %r12               // r12 = m4

    // Compute m8 = m * 8 (byte stride for rows)
    movq    %rdi, %r13
    shlq    $3, %r13                // r13 = m8

    // Compute m4_8 = m4 * 8 (byte offset for vectorized part)
    movq    %r12, %r14
    shlq    $3, %r14                // r14 = m4_8

    // Zero s array (m elements)
    vxorpd  %ymm0, %ymm0, %ymm0     // ymm0 = 0
    xorq    %rax, %rax              // j = 0
    testq   %r12, %r12
    jz      .Lzero_rem
.Lzero_vec:
    vmovupd %ymm0, (%rcx,%rax,8)    // store 4 zeros
    addq    $4, %rax
    cmpq    %r12, %rax
    jne     .Lzero_vec
.Lzero_rem:
    movq    %rdi, %rax
    subq    %r12, %rax              // remainder count
    testq   %rax, %rax
    jz      .Lzero_done
    leaq    (%rcx,%r14), %r11       // base_s + m4_8
    xorq    %r15, %r15              // idx = 0
.Lzero_scalar:
    vmovq   %xmm0, (%r11,%r15,8)    // store zero (scalar)
    incq    %r15
    decq    %rax
    jnz     .Lzero_scalar
.Lzero_done:

    // Outer loop over rows i = 0..n-1
    xorq    %rbx, %rbx              // i = 0
    movq    %rdx, %r11              // base_A_i = A

.Louter_loop:
    cmpq    %rsi, %rbx
    jge     .Louter_done

    // Broadcast r[i] to ymm1
    vmovsd  (%r10,%rbx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    // Accumulator for q[i]
    vxorpd  %ymm2, %ymm2, %ymm2     // ymm2 = 0

    // Inner vectorized loop over j (step 4)
    xorq    %rax, %rax              // j = 0
    testq   %r12, %r12
    jz      .Linner_rem
.Linner_loop:
    vmovupd (%r11,%rax,8), %ymm3    // A[i][j..j+3]
    vmovupd (%r9,%rax,8), %ymm4     // p[j..j+3]

    vmulpd  %ymm4, %ymm3, %ymm5     // A * p
    vaddpd  %ymm5, %ymm2, %ymm2     // accumulate q_sum

    vmulpd  %ymm1, %ymm3, %ymm5     // A * r[i]
    vmovupd (%rcx,%rax,8), %ymm6    // s[j..j+3]
    vaddpd  %ymm5, %ymm6, %ymm6     // s += A * r[i]
    vmovupd %ymm6, (%rcx,%rax,8)    // store back

    addq    $4, %rax
    cmpq    %r12, %rax
    jne     .Linner_loop

.Linner_rem:
    // Scalar remainder loop for j = m4 .. m-1
    movq    %rdi, %rax
    subq    %r12, %rax              // remainder count
    testq   %rax, %rax
    jz      .Lhsum
    xorq    %r15, %r15              // idx = 0
.Lrem_loop:
    vmovsd  (%r11,%r14,%r15,8), %xmm3   // A[i][m4+idx]
    vmovsd  (%r9,%r14,%r15,8), %xmm4    // p[m4+idx]
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2         // accumulate to low element of ymm2

    vmulsd  %xmm1, %xmm3, %xmm3         // A * r[i]
    vaddsd  (%rcx,%r14,%r15,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%r14,%r15,8)   // update s

    incq    %r15
    decq    %rax
    jnz     .Lrem_loop

.Lhsum:
    // Horizontal sum of ymm2 -> q[i]
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3   // swap the two doubles
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rbx,8)      // store q[i]

    // Advance to next row
    addq    %r13, %r11               // base_A_i += m8
    incq    %rbx
    jmp     .Louter_loop

.Louter_done:
    // Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size bicg, .-bicg
