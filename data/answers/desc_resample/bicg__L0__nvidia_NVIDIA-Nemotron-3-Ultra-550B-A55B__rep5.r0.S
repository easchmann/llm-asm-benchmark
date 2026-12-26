.text
.globl bicg
.type bicg, @function
bicg:
    # Prologue: save callee-saved registers and align stack
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # 16-byte alignment for AVX

    # Load arguments (System V AMD64 calling convention)
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rbp+16] = r
    movq    %rdi, %r11          # r11 = m
    movq    %rsi, %r12          # r12 = n
    movq    %rdx, %r13          # r13 = A (base)
    movq    %rcx, %r14          # r14 = s (base)
    movq    %r8,  %r15          # r15 = q (base)
    movq    %r9,  %rbx          # rbx = p (base)
    movq    16(%rbp), %r10      # r10 = r (base)

    # Precompute constants
    movq    %r11, %rax
    andq    $-4, %rax           # rax = m4 = m & ~3 (multiple of 4)
    movq    %rax, %r8
    shlq    $3, %r8             # r8 = m4 * 8 (byte limit for vector loop)
    movq    %r11, %r9
    shlq    $3, %r9             # r9 = m * 8 (row stride in bytes)

    # Zero s array (size m)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx
    testq   %r8, %r8
    jz      2f
1:  # vector zero loop
    vmovupd %ymm0, (%r14,%rcx)
    addq    $32, %rcx
    cmpq    %r8, %rcx
    jne     1b
2:  # scalar remainder for s
    movq    %r8, %rax
    shrq    $3, %rax            # rax = m4
    movq    %r11, %rdx
    subq    %rax, %rdx          # rdx = remainder count
    jz      3f
    leaq    (%r14,%r8), %rsi    # start of remainder
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rdx
    jnz     2b
3:

    # Outer loop over i (0..n-1)
    xorq    %rbp, %rbp          # i = 0
    movq    %r13, %rdx          # current A row pointer = A_base
.outer_loop:
    cmpq    %r12, %rbp
    jge     .end_outer

    # Initialize q[i] accumulator
    vxorpd  %xmm5, %xmm5, %xmm5     # xmm5 = scalar q_accum
    # Broadcast r[i]
    vbroadcastsd (%r10,%rbp,8), %ymm0
    # Zero vector accumulator for q
    vxorpd  %ymm4, %ymm4, %ymm4

    # Vector inner loop over j (step 4)
    xorq    %rcx, %rcx              # byte offset = j*8
    testq   %r8, %r8
    jz      .vector_loop_end
.vector_loop:
    vmovupd (%rdx,%rcx), %ymm1      # A[i*m + j : j+3]
    vmovupd (%rbx,%rcx), %ymm2      # p[j : j+3]
    vmovupd (%r14,%rcx), %ymm3      # s[j : j+3]

    vmulpd  %ymm0, %ymm1, %ymm5     # r[i] * A
    vaddpd  %ymm5, %ymm3, %ymm3     # s += r[i]*A
    vmovupd %ymm3, (%r14,%rcx)      # store s

    vmulpd  %ymm1, %ymm2, %ymm5     # A * p
    vaddpd  %ymm5, %ymm4, %ymm4     # accumulate q vector

    addq    $32, %rcx
    cmpq    %r8, %rcx
    jne     .vector_loop
.vector_loop_end:
    # Reduce ymm4 (4 partial sums) to scalar and add to xmm5
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5

    # Scalar remainder loop for j = m4 .. m-1
    movq    %r8, %rax
    shrq    $3, %rax                # rax = m4
    movq    %r11, %rcx
    subq    %rax, %rcx              # rcx = remainder count
    jz      .store_q
    leaq    (%rdx,%r8), %rsi        # A row remainder
    leaq    (%rbx,%r8), %rdi        # p remainder
    leaq    (%r14,%r8), %rax        # s remainder
    vmovsd  %xmm0, %xmm6            # scalar r[i]
.remainder_loop:
    vmovsd  (%rsi), %xmm1           # A_ij
    vmovsd  (%rdi), %xmm2           # p_j
    vmovsd  (%rax), %xmm3           # s_j

    vmulsd  %xmm6, %xmm1, %xmm4     # r_i * A_ij
    vaddsd  %xmm4, %xmm3, %xmm3     # s_j += ...
    vmovsd  %xmm3, (%rax)           # store s_j

    vmulsd  %xmm1, %xmm2, %xmm4     # A_ij * p_j
    vaddsd  %xmm4, %xmm5, %xmm5     # q_accum += ...

    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %rax
    decq    %rcx
    jnz     .remainder_loop

.store_q:
    vmovsd  %xmm5, (%r15,%rbp,8)    # q[i] = q_accum

    # Next row
    incq    %rbp
    addq    %r9, %rdx               # advance A row pointer by m*8
    jmp     .outer_loop

.end_outer:
    # Epilogue
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size bicg, .-bicg
