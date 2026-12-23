/**
 * void gemver(long n, double alpha, double beta, double *A, const double *u1,
 *             const double *v1, const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * System V AMD64 ABI:
 * rdi: n
 * xmm0: alpha
 * xmm1: beta
 * rsi: A
 * rdx: u1
 * rcx: v1
 * r8:  u2
 * r9:  v2
 * rsp+8: w
 * rsp+24: x
 * rsp+32: y
 * rsp+40: z
 */

    .text
    .globl gemver
    .type gemver, @function

gemver:
    # --------------------------------------------------------------------
    # Prologue: Save callee-saved registers
    # --------------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # --------------------------------------------------------------------
    # Load stack arguments
    # --------------------------------------------------------------------
    movq    56(%rsp), %rbx   # Load w
    movq    72(%rsp), %rbp   # Load x
    movq    80(%rsp), %r12   # Load y
    movq    88(%rsp), %r13   # Load z

    # --------------------------------------------------------------------
    # Save alpha and beta in callee-saved XMM registers if needed.
    # Since we do not call functions, we can keep them in xmm0/xmm1
    # provided we save/restore original caller state.
    # Simpler: move to XMM8/XMM9 and save those.
    # However, callers only expect xmm0-1 preserved if callee-saved (which they aren't).
    # But we need to use xmm0/1 for arguments eventually? No, we can keep them there.
    # Optimization: vinsertf128/vectorize.
    # For correctness and simplicity within constraints:
    # Keep alpha in xmm8, beta in xmm9.
    # Wait, requiring stack arguments doesn't require saving XMMs if not modified.
    # But XMM0/XMM1 hold parameters. We will overwrite them during computation.
    # So let's move them to XMM8/XMM9 immediately.
    movapd  %xmm0, %xmm8     # alpha
    movapd  %xmm1, %xmm9     # beta

    # Argument registers to push/pop:
    # rdi, rsi, rdx, rcx, r8, r9 are caller-saved.
    # We don't need to preserve them across the function boundary.

    # --------------------------------------------------------------------
    # Precompute constants
    # --------------------------------------------------------------------
    vmovddup %xmm8, %ymm8    # ymm8 = [alpha, alpha, alpha, alpha]
    vmovddup %xmm9, %ymm9    # ymm9 = [beta,  beta,  beta,  beta ]

    # --------------------------------------------------------------------
    # Arguments setup
    # --------------------------------------------------------------------
    # rdi = n
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2

    # --------------------------------------------------------------------
    # Loop 1: A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # for (i = 0; i < n; i++)
    #   for (j = 0; j < n; j++)
    # --------------------------------------------------------------------
    
    # We can optimize this using row updates.
    # A row pointer = rsi + i * n * 8

    xorq    %r10, %r10       # i = 0
.gemver_loop1_rows:
    cmpq    %rdi, %r10
    jge     .gemver_loop1_done

    # Precompute row offset
    movq    %r10, %rax
    imulq   %rdi, %rax       # rax = i * n
    leaq    (%rsi, %rax, 8), %r11 # r11 = &A[i][0]

    # Load scalars for this row
    vmovsd  (%rdx, %r10, 8), %xmm2 # u1[i]
    vmovsd  (%r8,  %r10, 8), %xmm3 # u2[i]
    vmovddup %xmm2, %ymm2
    vmovddup %xmm3, %ymm3

    # Inner Loop Vectorized
    xorq    %r15, %r15       # j = 0
    movq    %rdi, %r14
    shrq    $2, %r14         # n / 4
    testq   %r14, %r14
    jz      .gemver_loop1_scalar_cleanup

.gemver_loop1_vec:
    vmovupd (%rcx, %r15, 8), %ymm4   # v1[j]
    vmovupd (%r9,  %r15, 8), %ymm5   # v2[j]
    
    vmulpd  %ymm2, %ymm4, %ymm4      # u1[i] * v1[j]
    vmulpd  %ymm3, %ymm5, %ymm5      # u2[i] * v2[j]

    vaddpd  %ymm5, %ymm4, %ymm4      # sum

    vaddpd  (%r11, %r15, 8), %ymm4, %ymm6 # A[i][j] + sum
    vmovupd %ymm6, (%r11, %r15, 8)

    addq    $4, %r15
    cmpq    %r15, %r14
    jg      .gemver_loop1_vec

    # Update r15 (j) for scalar cleanup
    movq    %rdi, %r14       # reset r14 to n for calculation? 
    # Actually j is in r15. We just need to continue from r15.
    # No, we need to jump to scalar loop with j = r15.

.gemver_loop1_scalar_cleanup:
    # r15 contains current j
    cmpq    %rdi, %r15
    jge     .gemver_loop1_next_row

.gemver_loop1_scalar:
    vmovsd  (%rcx, %r15, 8), %xmm4
    vmovsd  (%r9,  %r15, 8), %xmm5
    
    vmulsd  %xmm2, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm5, %xmm5
    
    vaddsd  (%r11, %r15, 8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm6
    vmovsd  %xmm6, (%r11, %r15, 8)

    incq    %r15
    cmpq    %rdi, %r15
    jl      .gemver_loop1_scalar

.gemver_loop1_next_row:
    incq    %r10
    jmp     .gemver_loop1_rows

.gemver_loop1_done:

    # --------------------------------------------------------------------
    # Loop 2: x[i] += beta * A[j*n + i] * y[j]
    # This accesses A column-wise. Stride is n*8.
    # We can vectorize x directly.
    # for (i = 0; i < n; i++)
    #   for (j = 0; j < n; j++)
    #     x[i] += beta * y[j] * A[j][i]
    # --------------------------------------------------------------------
    
    # Outer loop i (vectorized by 4)
    xorq    %r10, %r10       # i = 0
    movq    %rdi, %r14
    andq    $-4, %r14        # limit for vector loop (n aligned down to 4)

.gemver_loop2_vec_i:
    cmpq    %r14, %r10
    jge     .gemver_loop2_scalar_i

    # Load x[i..i+3]
    vmovupd (%rbp, %r10, 8), %ymm12

    # Inner loop j
    xorq    %rax, %rax       # j = 0
    
    # We compute sum over j of (beta * y[j] * A[j][i])
    # optimization: accumulate into ymm4
    vpxor   %ymm4, %ymm4, %ymm4

.gemver_loop2_vec_j:
    cmpq    %rdi, %rax
    jge     .gemver_loop2_vec_i_update

    # scalars
    vmovsd  (%r12, %rax, 8), %xmm5 # y[j]
    # Broadcast y[j]
    vmovddup %xmm5, %ymm5

    # A[j][i] is at rsi + (j*n + i)*8
    movq    %rax, %r11
    imulq   %rdi, %r11
    addq    %r10, %r11       # index = j*n + i
    vmovupd (%rsi, %r11, 8), %ymm6 # A[j][i..i+3]

    vmulpd  %ymm6, %ymm5, %ymm6    # A * y
    vaddpd  %ymm6, %ymm4, %ymm4    # Accumulate

    incq    %rax
    jmp     .gemver_loop2_vec_j

.gemver_loop2_vec_i_update:
    # Multiply accumulation by beta
    vmulpd  %ymm9, %ymm4, %ymm4    # sum * beta
    
    # Add to x
    vaddpd  %ymm4, %ymm12, %ymm12
    vmovupd %ymm12, (%rbp, %r10, 8)

    addq    $4, %r10
    jmp     .gemver_loop2_vec_i

.gemver_loop2_scalar_i:
    cmpq    %rdi, %r10
    jge     .gemver_loop2_done

    # Load x[i]
    vmovsd  (%rbp, %r10, 8), %xmm12

    # Inner loop j
    xorq    %rax, %rax
    vpxor   %xmm4, %xmm4, %xmm4

.gemver_loop2_scalar_j:
    cmpq    %rdi, %rax
    jge     .gemver_loop2_scalar_i_update

    vmovsd  (%r12, %rax, 8), %xmm5 # y[j]

    movq    %rax, %r11
    imulq   %rdi, %r11
    addq    %r10, %r11
    vmovsd  (%rsi, %r11, 8), %xmm6 # A[j][i]

    vmulsd  %xmm6, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4

    incq    %rax
    jmp     .gemver_loop2_scalar_j

.gemver_loop2_scalar_i_update:
    vmulsd  %xmm9, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm12, %xmm12
    vmovsd  %xmm12, (%rbp, %r10, 8)

    incq    %r10
    jmp     .gemver_loop2_scalar_i

.gemver_loop2_done:

    # --------------------------------------------------------------------
    # Loop 3: x[i] += z[i]
    # Fully vectorizable
    # --------------------------------------------------------------------
    xorq    %r10, %r10
    movq    %rdi, %r14
    andq    $-4, %r14

.gemver_loop3_vec:
    cmpq    %r14, %r10
    jge     .gemver_loop3_scalar

    vmovupd (%rbp, %r10, 8), %ymm0 # x
    vmovupd (%r13, %r10, 8), %ymm1 # z
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp, %r10, 8)

    addq    $4, %r10
    jmp     .gemver_loop3_vec

.gemver_loop3_scalar:
    cmpq    %rdi, %r10
    jge     .gemver_loop3_done

    vmovsd  (%rbp, %r10, 8), %xmm0
    vmovsd  (%r13, %r10, 8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp, %r10, 8)

    incq    %r10
    jmp     .gemver_loop3_scalar

.gemver_loop3_done:

    # --------------------------------------------------------------------
    # Loop 4: w[i] += alpha * A[i*n + j] * x[j]
    # Row-wise access of A. Vectorizable.
    # --------------------------------------------------------------------
    
    xorq    %r10, %r10       # i = 0

.gemver_loop4_rows:
    cmpq    %rdi, %r10
    jge     .gemver_done

    # Compute row pointer for A
    movq    %r10, %rax
    imulq   %rdi, %rax
    leaq    (%rsi, %rax, 8), %r11 # &A[i][0]

    # Vectorized Inner Loop
    xorq    %r15, %r15       # j = 0
    movq    %rdi, %r14
    andq    $-4, %r14
    
    # Accumulate w[i] (scalar) or vectorized?
    # Since we read A row-by-row, we can calculate sums in vector registers
    # and sum them up horizontally at the end of the row.
    
    vpxor   %ymm4, %ymm4, %ymm4 # accumulator vector

.gemver_loop4_vec:
    cmpq    %r14, %r15
    jge     .gemver_loop4_reduce_vec

    vmovupd (%r11, %r15, 8), %ymm0 # A[i][j]
    vmovupd (%rbp, %r15, 8), %ymm1 # x[j]

    vmulpd  %ymm1, %ymm0, %ymm0    # prod
    vaddpd  %ymm0, %ymm4, %ymm4    # acc += prod

    addq    $4, %r15
    jmp     .gemver_loop4_vec

.gemver_loop4_reduce_vec:
    # Horizontal sum of ymm4
    vhaddpd %ymm4, %ymm4, %ymm5    # [a0+a1, b0+b1, a2+a3, b2+b3] (messy)
    # Better: vextractf128 and add
    
    # Let's just process scalar remainder first into vector accumulator? 
    # Simpler: Do scalar loop for remainder, adding to xmm4.
    # But we have chunked vector data in ymm4.
    # Let's do reductions when we switch to scalar.
    
    # Actually just continue to scalar loop, adding to a scalar accumulator.
    
    vextractf128 $0, %ymm4, %xmm0   # Low half
    vextractf128 $1, %ymm4, %xmm1   # High half
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpcklpd %xmm0, %xmm0, %xmm5   # duplicate [A, B] -> [A, A]?
    # Standard horizontal sum for 4 doubles:
    vhaddpd %xmm0, %xmm0, %xmm0     # [A+B, A+B, ...]
    # Now xmm0[0] has sum of 4
    vmovsd  %xmm0, %xmm6, %xmm6     # copy to scalar, but keep garbage in others?
    # Just move to register
    # Actually easier: vaddpd xmm0, xmm0 with swap
    # Let's use standard:
    # xmm0 = [a, b] (after extract)
    # vhaddpd xmm0, xmm0 -> [a+b, a+b]
    
    # Start scalar accumulator from this
    vmovsd  %xmm0, %xmm7, %xmm7     # scalar acc = sum_vec
    
    # Scalar Cleanup
    cmpq    %rdi, %r15
    jge     .gemver_loop4_store

.gemver_loop4_scalar:
    vmovsd  (%r11, %r15, 8), %xmm0
    vmovsd  (%rbp, %r15, 8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    incq    %r15
    cmpq    %rdi, %r15
    jl      .gemver_loop4_scalar

.gemver_loop4_store:
    # w[i] += alpha * sum
    vmovsd  (%rbx, %r10, 8), %xmm1 # w[i]
    vmulsd  %xmm8, %xmm7, %xmm7    # alpha * sum
    vaddsd  %xmm7, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx, %r10, 8)

    incq    %r10
    jmp     .gemver_loop4_rows

.gemver_done:
    # --------------------------------------------------------------------
    # Epilogue
    # --------------------------------------------------------------------
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemver, .-gemver
