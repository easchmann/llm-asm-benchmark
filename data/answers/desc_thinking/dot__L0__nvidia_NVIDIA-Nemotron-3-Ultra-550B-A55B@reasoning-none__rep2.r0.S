    .text
    .globl dot
    .type dot, @function
dot:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx                    # Callee-saved
    pushq   %r12                    # Callee-saved
    pushq   %r13                    # Callee-saved
    pushq   %r14                    # Callee-saved
    pushq   %r15                    # Callee-saved

    # Arguments:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)

    testq   %rdi, %rdi
    jle     .L_return_zero          # If n <= 0, return 0.0 (problem states n>=1, but safe check)

    # Zero accumulators
    vxorpd  %ymm0, %ymm0, %ymm0     # sum0
    vxorpd  %ymm1, %ymm1, %ymm1     # sum1
    vxorpd  %ymm2, %ymm2, %ymm2     # sum2
    vxorpd  %ymm3, %ymm3, %ymm3     # sum3

    movq    %rdi, %rcx              # rcx = n
    movq    %rsi, %r8               # r8 = x
    movq    %rdx, %r9               # r9 = y

    shrq    $4, %rcx                # rcx = n / 4 (number of 4-double iterations)
    jz      .L_tail                 # If n < 4, skip vector loop

    # Check 32-byte alignment for x and y
    testq   $31, %r8
    jnz     .L_unaligned_loop
    testq   $31, %r9
    jnz     .L_unaligned_loop

.L_aligned_loop:
    # Load 4 doubles (32 bytes) from x and y using aligned loads
    vmovapd (%r8), %ymm4
    vmovapd (%r9), %ymm5
    # Multiply
    vmulpd  %ymm5, %ymm4, %ymm4
    # Accumulate
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovapd 32(%r8), %ymm4
    vmovapd 32(%r9), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovapd 64(%r8), %ymm4
    vmovapd 64(%r9), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovapd 96(%r8), %ymm4
    vmovapd 96(%r9), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $128, %r8               # Advance x by 16 doubles (4 * 4 doubles)
    addq    $128, %r9               # Advance y by 16 doubles
    decq    %rcx
    jnz     .L_aligned_loop

    jmp     .L_reduce

.L_unaligned_loop:
    # Unaligned loads
    vmovupd (%r8), %ymm4
    vmovupd (%r9), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%r8), %ymm4
    vmovupd 32(%r9), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%r8), %ymm4
    vmovupd 64(%r9), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%r8), %ymm4
    vmovupd 96(%r9), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $128, %r8
    addq    $128, %r9
    decq    %rcx
    jnz     .L_unaligned_loop

.L_reduce:
    # Horizontal reduction of 4 ymm accumulators into xmm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Reduce ymm0 (4 doubles) to xmm0 (2 doubles) then to scalar
    vextractf128 $1, %ymm0, %xmm1   # High 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # Add high to low
    vhaddpd %xmm0, %xmm0, %xmm0     # Horizontal add low 128: xmm0[0]+xmm0[1] -> xmm0[0]

.L_tail:
    # Handle remaining elements (n % 16 processed in vector loop, but we processed 16 per iter)
    # Calculate remaining count: original n - (iterations * 16)
    # We have rcx = 0 here. Original n in rdi.
    # We can calculate address of remaining elements.
    # r8, r9 currently point past the vector-processed elements.
    # Remaining count = rdi - (processed_count)
    # processed_count = (original_rcx - current_rcx) * 16. Since current_rcx=0, processed = original_rcx * 16.
    # But we overwrote rcx. Let's recompute remaining using pointers.
    # Start x = rsi, current x = r8. Processed bytes = r8 - rsi. Processed doubles = (r8 - rsi) / 8.
    # Remaining = rdi - (r8 - rsi) / 8.
    movq    %rsi, %rcx
    subq    %r8, %rcx
    negq    %rcx                    # rcx = r8 - rsi (bytes processed)
    shrq    $3, %rcx                # rcx = doubles processed
    movq    %rdi, %rax
    subq    %rcx, %rax              # rax = remaining doubles
    jz      .L_done

    # Scalar cleanup loop
    vxorpd  %xmm1, %xmm1, %xmm1     # Scalar accumulator (low 64 bits of xmm1)
.L_scalar_loop:
    vmovsd  (%r8), %xmm2
    vmovsd  (%r9), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $8, %r8
    addq    $8, %r9
    decq    %rax
    jnz     .L_scalar_loop

    vaddsd  %xmm1, %xmm0, %xmm0     # Add scalar remainder to vector result

.L_done:
    # Result in xmm0 (low 64 bits)
    jmp     .L_epilogue

.L_return_zero:
    vxorpd  %xmm0, %xmm0, %xmm0

.L_epilogue:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size dot, .-dot
