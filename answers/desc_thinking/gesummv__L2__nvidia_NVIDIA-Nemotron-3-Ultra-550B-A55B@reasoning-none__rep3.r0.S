.text
.balign 16
.global gesummv
.type gesummv, @function

gesummv:
    # Prologue: Save callee-saved registers used in this function
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment (System V AMD64 ABI):
    # RDI = n, RSI = alpha, RDX = beta, RCX = A, R8 = B, R9 = tmp
    # Stack: [RSP+48] = x, [RSP+56] = y

    movq    %rdi, %rbp        # %rbp = n
    movq    %rcx, %r12        # %r12 = A
    movq    %r8, %r13         # %r13 = B
    movq    %r9, %r14         # %r14 = tmp
    movq    48(%rsp), %r15    # %r15 = x
    movq    56(%rsp), %rbx    # %rbx = y

    # Load alpha and beta into XMM registers and broadcast to YMM
    vmovsd  %xmm1, %xmm1      # alpha (already in xmm1)
    vmovsd  %xmm2, %xmm2      # beta (already in xmm2)
    vbroadcastsd %xmm1, %ymm1 # ymm1 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm2, %ymm2 # ymm2 = [beta, beta, beta, beta]

    # Initialize tmp = alpha * (A * x)
    # We use ymm0 for the accumulator
    xorq    %rax, %rax        # row index i = 0
    xorq    %rdx, %rdx        # column index j (inner loop)

.loop_i:
    # Check if i >= n
    cmpq    %rbp, %rax
    jge     .done_init_tmp

    # Initialize accumulator to 0
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rdx, %rdx        # j = 0

.loop_j:
    # Check if j >= n (process 4 elements per iteration)
    leaq    (%rdx,%rdx,4), %rcx  # rcx = j * 5? No, better: compare j with n
    cmpq    %rbp, %rdx
    jge     .store_tmp

    # Load 4 elements of A[i, j:j+4]
    vmovupd (%r12,%rdx,8), %ymm3       # A[i][j..j+3]
    # Load 4 elements of x[j:j+4]
    vmovupd (%r15,%rdx,8), %ymm4       # x[j..j+3]
    # Multiply and accumulate
    vfmadd231pd %ymm3, %ymm4, %ymm0    # ymm0 += ymm3 * ymm4

    addq    $4, %rdx
    jmp     .loop_j

.store_tmp:
    # Horizontal sum of ymm0 (4 doubles)
    # Extract high 128 bits
    vextractf128 $1, %ymm0, %xmm3
    # Add low and high 128 bits
    vaddpd  %xmm3, %xmm0, %xmm0
    # Swap adjacent pairs (64-bit)
    vperm2f128 $1, %ymm0, %ymm0, %ymm3 # Not needed for xmm
    # For xmm: haddpd adds adjacent pairs
    vhaddpd %xmm0, %xmm0, %xmm0
    # Now xmm0[0] contains the sum
    vmovsd  %xmm0, (%r14,%rax,8)       # tmp[i] = sum

    # Multiply by alpha immediately? No, spec says tmp holds A*x. We do alpha later.
    # But to save a pass, we can multiply by alpha here.
    # However, spec: "tmp may hold the intermediate vector A x".
    # Let's store A*x in tmp, then do y = alpha*tmp + beta*B*x.
    # Actually, we can fuse: tmp[i] = alpha * sum(A[i]*x).
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax,8)       # tmp[i] = alpha * (A[i] * x)

    incq    %rax
    addq    %rbp, %r12                # Advance A pointer by n*8 bytes (next row)
    jmp     .loop_i

.done_init_tmp:
    # Restore A pointer (not strictly needed as we don't use A anymore, but clean)
    # Actually, we modified r12. We don't need A anymore.
    # Now compute y = tmp + beta * (B * x)
    # tmp is in r14, B in r13, x in r15, y in rbx

    xorq    %rax, %rax        # i = 0
    xorq    %rdx, %rdx

.loop_i2:
    cmpq    %rbp, %rax
    jge     .done

    # Load tmp[i] (which is alpha*A[i]*x)
    vmovsd  (%r14,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [tmp[i], tmp[i], tmp[i], tmp[i]] -> No, we need scalar for final add.
    # Better: keep accumulator in xmm0 (scalar) for the dot product of B row.
    vxorpd  %xmm3, %xmm3, %xmm3 # Accumulator for B[i] * x
    xorq    %rdx, %rdx

.loop_j2:
    cmpq    %rbp, %rdx
    jge     .store_y

    # Load 4 elements of B[i, j:j+4]
    vmovupd (%r13,%rdx,8), %ymm4       # B[i][j..j+3]
    # Load 4 elements of x[j:j+4]
    vmovupd (%r15,%rdx,8), %ymm5       # x[j..j+3]
    # Multiply and accumulate
    vfmadd231pd %ymm4, %ymm5, %ymm3    # ymm3 += ymm4 * ymm5

    addq    $4, %rdx
    jmp     .loop_j2

.store_y:
    # Horizontal sum of ymm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    # xmm3[0] = sum(B[i] * x)

    # Multiply by beta
    vmulsd  %xmm2, %xmm3, %xmm3        # xmm3 = beta * sum

    # Add tmp[i] (alpha * A[i] * x) which is in xmm0
    vaddsd  %xmm0, %xmm3, %xmm3

    # Store to y[i]
    vmovsd  %xmm3, (%rbx,%rax,8)

    incq    %rax
    addq    %rbp, %r13                # Advance B pointer by n*8 bytes
    jmp     .loop_i2

.done:
    # Epilogue: Restore callee-saved registers
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gesummv, .-gesummv

