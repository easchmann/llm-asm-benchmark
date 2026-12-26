.text
.globl gemver
.type gemver, @function

gemver:
    # System V x86-64 calling convention:
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # xmm0 = alpha, xmm1 = beta
    # w, x, y, z are on the stack at 8, 16, 24, 32(%rsp)

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After pushing 5 registers (40 bytes), original stack args are at:
    # 48(%rsp)=w, 56(%rsp)=x, 64(%rsp)=y, 72(%rsp)=z
    movq    48(%rsp), %r10       # w
    movq    56(%rsp), %r11       # x
    movq    64(%rsp), %rbx       # y
    movq    72(%rsp), %r12       # z

    # Save alpha and beta
    subq    $16, %rsp
    movsd   %xmm0, 0(%rsp)       # save alpha
    movsd   %xmm1, 8(%rsp)       # save beta

    # ============ STEP 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ============
    movq    $0, %rax              # i = 0

1:  cmpq    %rdi, %rax
    jge     2f

    # Row i of A
    movq    %rax, %r14
    imulq   %rdi, %r14
    imulq   $8, %r14
    leaq    (%rsi,%r14), %r13    # &A[i][0]

    # Load u1[i] and broadcast to all 8 lanes of ymm
    movsd   0(%rdx,%rax,8), %xmm4
    vcvtpd2ps %xmm4, %xmm4       # scalar to 4 float? No, we need double broadcast
    
    # Actually, let's use vpbroadcastd or similar.
    # For doubles: vpbroadcastsd? No, that's SSE4.1.
    # Let's use vextractf128 or just load and replicate.
    # Simplest for AVX: 
    # Load scalar double into xmm0
    # Use vpbroadcastd on 32-bit? No, data is double.
    
    # Let's use:
    # movsd src, xmm0
    # vinsertf128 to get full ymm? No.
    
    # Best way to broadcast a scalar double to all 8 lanes of a YMM register in AVX (non-FMA):
    # 1. Load scalar into xmm0
    # 2. Use vinsertf128 to copy to high 128? No, that requires source.
    # 3. Use vpermq? No.
    
    # Alternative: Use two 128-bit broadcasts and insert.
    # Or use vpbroadcastd on the low 32 bits? No, double is 64 bits.
    
    # Let's stick to 128-bit broadcasts and use 256-bit operations where possible.
    # Actually, `vpbroadcastsd` is SSE4.1, not AVX.
    # `vpbroadcastd` is SSSE3.
    
    # To broadcast a scalar double to all 8 lanes of a 256-bit register:
    # We can do:
    #   movsd src, xmm0
    #   vmovddup xmm0, xmm0   # 2 copies in 128 bits
    #   vinsertf128 1, xmm0, xmm0, ymm0  # copy low 128 to high 128
    # This works and is efficient.
    
    movsd   0(%rdx,%rax,8), %xmm4
    vmovddup %xmm4, %xmm4
    vinsertf128 $1, %xmm4, %xmm4, %ymm4  # ymm4 = u1[i] in all 8 lanes

    movsd   0(%r8,%rax,8), %xmm5
    vmovddup %xmm5, %xmm5
    vinsertf128 $1, %xmm5, %xmm5, %ymm5  # ymm5 = u2[i] in all 8 lanes

    # Vectorized column loop
    movq    $0, %r14              # j = 0 (in doubles)
    movq    %rdi, %r15            # save n in r15

101:
    subq    %r14, %r15
    cmpq    $4, %r15
    jl      102f
    # r15 still holds remaining count, but we need n for next iteration? No, we just advance.
    # We don't need to restore rdi here since we use r14 and r15 as counters.
    # Wait, r15 was set to n. We use it as remaining. That's fine.
    
    # Load 4 doubles from A[i][j..j+3]
    vmovupd (%r13,%r14,8), %ymm0
    # Load 4 doubles from v1[j..j+3]
    vmovupd (%rcx,%r14,8), %ymm1
    # Load 4 doubles from v2[j..j+3]
    vmovupd (%r9,%r14,8), %ymm2

    # Compute u1[i]*v1[j..j+3]
    vmulpd  %ymm4, %ymm1, %ymm1
    # Compute u2[i]*v2[j..j+3]
    vmulpd  %ymm5, %ymm2, %ymm2
    # Add: A + u1*v1 + u2*v2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    # Store back
    vmovupd %ymm0, (%r13,%r14,8)

    addq    $4, %r14
    jmp     101b

102:
    # Scalar tail
    movq    %rdi, %r15            # restore n for comparison? No, we use r15 as remaining.
    # We need to loop until r14 >= n
    movq    %rdi, %r15
    cmpq    %r15, %r14
    jge     103f

    movsd   0(%r13,%r14,8), %xmm0
    movsd   0(%rcx,%r14,8), %xmm1
    mulsd   %xmm4, %xmm1
    addsd   %xmm1, %xmm0
    movsd   0(%r9,%r14,8), %xmm2
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, 0(%r13,%r14,8)

    addq    $1, %r14
    jmp     102b

103:
    addq    $1, %rax
    jmp     1b

2:  # ============ STEP 2: x[i] += beta * sum_j A[j][i] * y[j] ============
    movq    $0, %rax              # i = 0 (column index)

3:  cmpq    %rdi, %rax
    jge     4f

    # Compute dot product of column i of A with y
    xorpd   %xmm0, %xmm0          # dot = 0
    movq    $0, %r14              # j = 0 (row index)

301:
    cmpq    %rdi, %r14
    jge     302f

    # A[j][i] is at A + (j*n + i)*8
    movq    %r14, %r15
    imulq   %rdi, %r15
    addq    %rax, %r15
    imulq   $8, %r15
    leaq    (%rsi,%r15), %r13

    movsd   0(%r13), %xmm1        # A[j][i]
    movsd   0(%rbx,%r14,8), %xmm2 # y[j]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    addq    $1, %r14
    jmp     301b

302:
    movsd   8(%rsp), %xmm1        # beta
    mulsd   %xmm1, %xmm0
    movsd   0(%r11,%rax,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 0(%r11,%rax,8)

    addq    $1, %rax
    jmp     3b

4:  # ============ STEP 3: x[i] += z[i] ============
    movq    $0, %rax              # i = 0

5:  cmpq    %rdi, %rax
    jge     6f

    movsd   0(%r11,%rax,8), %xmm0
    movsd   0(%r12,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%r11,%rax,8)

    addq    $1, %rax
    jmp     5b

6:  # ============ STEP 4: w[i] += alpha * sum_j A[i][j] * x[j] ============
    movq    $0, %rax              # i = 0

7:  cmpq    %rdi, %rax
    jge     8f

    # Row i of A
    movq    %rax, %r15
    imulq   %rdi, %r15
    imulq   $8, %r15
    leaq    (%rsi,%r15), %r13    # &A[i][0]

    # Compute dot product of row i of A with x
    xorpd   %xmm0, %xmm0          # dot = 0
    movq    $0, %r14              # j = 0

701:
    cmpq    %rdi, %r14
    jge     702f

    movsd   0(%r13,%r14,8), %xmm1
    movsd   0(%r11,%r14,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    addq    $1, %r14
    jmp     701b

702:
    movsd   0(%rsp), %xmm1        # alpha
    mulsd   %xmm1, %xmm0
    movsd   0(%r10,%rax,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 0(%r10,%rax,8)

    addq    $1, %rax
    jmp     7b

8:  # Done
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
