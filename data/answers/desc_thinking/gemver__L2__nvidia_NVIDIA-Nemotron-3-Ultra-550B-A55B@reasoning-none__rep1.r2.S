.file   "gemver.S"
.text
.globl  gemver
.type   gemver, @function

# void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
# Registers (System V AMD64 ABI):
# RDI = n
# XMM0 = alpha
# XMM1 = beta
# RSI = A
# RDX = u1
# RCX = v1
# R8  = u2
# R9  = v2
# Stack: [rsp+8] = w, [rsp+16] = x, [rsp+24] = y, [rsp+32] = z

gemver:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = A
    movq    %rdx, %r14        # r14 = u1
    movq    %rcx, %r15        # r15 = v1
    movq    %r8,  %rbx        # rbx = u2
    movq    %r9,  %rbp        # rbp = v2

    # Save stack arguments (after pushing 6 registers, rsp points to saved rbp, 
    # original return address at 48(%rsp), then w at 56, x at 64, y at 72, z at 80)
    movq    56(%rsp), %rsi    # rsi = w
    movq    64(%rsp), %rdx    # rdx = x
    movq    72(%rsp), %rcx    # rcx = y
    movq    80(%rsp), %r8     # r8  = z

    # Save alpha and beta to stack
    subq    $32, %rsp
    movsd   %xmm0, 16(%rsp)   # save alpha
    movsd   %xmm1, 24(%rsp)   # save beta

    # ---------------------------------------------------------
    # Step 1: A = A + u1*v1^T + u2*v2^T
    # ---------------------------------------------------------
    testq   %r12, %r12
    jle     step1_done
    xorq    %rdi, %rdi        # i = 0
step1_outer_loop:
    # Load u1[i] and u2[i]
    movsd   (%r14,%rdi,8), %xmm2      # u1[i]
    movsd   (%rbx,%rdi,8), %xmm3      # u2[i]
    vbroadcastsd %xmm2, %ymm2         # ymm2 = [u1[i], u1[i], u1[i], u1[i]]
    vbroadcastsd %xmm3, %ymm3         # ymm3 = [u2[i], u2[i], u2[i], u2[i]]

    xorq    %rax, %rax        # j = 0
step1_inner_loop:
    # Load v1[j:j+3] and v2[j:j+3]
    vmovupd (%r15,%rax,8), %ymm0      # v1[4]
    vmovupd (%rbp,%rax,8), %ymm1      # v2[4]

    # Compute u1[i]*v1 + u2[i]*v2
    vmulpd  %ymm2, %ymm0, %ymm0       # u1[i]*v1
    vfmadd231pd %ymm3, %ymm1, %ymm0   # + u2[i]*v2

    # Load A[i*n + j:j+3], add, store
    leaq    (%r13,%rdi,8), %r9        # base = A + i*n*8
    vaddpd  (%r9,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)

    addq    $4, %rax
    cmpq    %r12, %rax
    jb      step1_inner_loop

    incq    %rdi
    cmpq    %r12, %rdi
    jb      step1_outer_loop
step1_done:

    # ---------------------------------------------------------
    # Step 2: x = x + beta * A^T * y + z
    # ---------------------------------------------------------
    testq   %r12, %r12
    jle     step3_start

    # First: x = x + z (vectorized by 4)
    xorq    %rax, %rax
step2_xz_loop:
    cmpq    %r12, %rax
    jae     step2_xz_done
    vmovupd (%rdx,%rax,8), %ymm0      # x
    vaddpd  (%r8,%rax,8), %ymm0, %ymm0 # + z
    vmovupd %ymm0, (%rdx,%rax,8)       # store x
    addq    $4, %rax
    jmp     step2_xz_loop
step2_xz_done:
    # Remainder for x+z (1-3 elements)
    movq    %r12, %r9
    andq    $3, %r9
    jz      step2_aty_start
    subq    %r9, %rax
step2_xz_rem_loop:
    movsd   (%rdx,%rax,8), %xmm0
    addsd   (%r8,%rax,8), %xmm0
    movsd   %xmm0, (%rdx,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jne     step2_xz_rem_loop

step2_aty_start:
    # Now x += beta * A^T * y
    # Load beta
    movsd   24(%rsp), %xmm0
    vbroadcastsd %xmm0, %ymm0         # ymm0 = beta

    # Process j in chunks of 16 (4 ymm registers)
    xorq    %rax, %rax          # j_base = 0
step2_jblock_loop:
    cmpq    %r12, %rax
    jae     step2_aty_done

    # Check if at least 16 elements remain
    movq    %r12, %r9
    subq    %rax, %r9
    cmpq    $16, %r9
    jl      step2_chunk_scalar

    # Zero 4 accumulators for 16 elements
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

    xorq    %rdi, %rdi          # i = 0
step2_i_loop16:
    # Load y[i]
    movsd   (%rcx,%rdi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1         # ymm1 = y[i]
    vmulpd  %ymm0, %ymm1, %ymm1       # ymm1 = beta * y[i]

    # Load A[i][j_base : j_base+15] (4 vectors)
    leaq    (%r13,%rdi,8), %r10       # row base
    vmovupd (%r10,%rax,8), %ymm2      # j_base+0..3
    vmovupd 32(%r10,%rax,8), %ymm3    # j_base+4..7
    vmovupd 64(%r10,%rax,8), %ymm8    # j_base+8..11
    vmovupd 96(%r10,%rax,8), %ymm9    # j_base+12..15

    # Multiply and accumulate
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    vmulpd  %ymm1, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm6, %ymm6
    vmulpd  %ymm1, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm7, %ymm7

    incq    %rdi
    cmpq    %r12, %rdi
    jb      step2_i_loop16

    # Add accumulators to x[j_base : j_base+15]
    vaddpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  32(%rdx,%rax,8), %ymm5, %ymm5
    vaddpd  64(%rdx,%rax,8), %ymm6, %ymm6
    vaddpd  96(%rdx,%rax,8), %ymm7, %ymm7

    vmovupd %ymm4, (%rdx,%rax,8)
    vmovupd %ymm5, 32(%rdx,%rax,8)
    vmovupd %ymm6, 64(%rdx,%rax,8)
    vmovupd %ymm7, 96(%rdx,%rax,8)

    addq    $16, %rax
    jmp     step2_jblock_loop

step2_chunk_scalar:
    # Handle remaining 1-15 elements with scalar loop
    movq    %rax, %rdi
step2_scalar_j_loop:
    cmpq    %r12, %rdi
    jae     step2_aty_done
    # Compute t = beta * sum_i y[i] * A[i][rdi]
    movsd   24(%rsp), %xmm0     # beta
    xorpd   %xmm1, %xmm1        # accumulator
    xorq    %r9, %r9            # i = 0
step2_scalar_i_loop:
    movsd   (%rcx,%r9,8), %xmm2     # y[i]
    mulsd   %xmm0, %xmm2            # beta * y[i]
    leaq    (%r13,%r9,8), %r10      # row i
    mulsd   (%r10,%rdi,8), %xmm2    # * A[i][j]
    addsd   %xmm2, %xmm1
    incq    %r9
    cmpq    %r12, %r9
    jb      step2_scalar_i_loop
    # Add to x[j]
    addsd   (%rdx,%rdi,8), %xmm1
    movsd   %xmm1, (%rdx,%rdi,8)
    incq    %rdi
    jmp     step2_scalar_j_loop

step2_aty_done:

step3_start:
    # ---------------------------------------------------------
    # Step 3: w = w + alpha * A * x
    # ---------------------------------------------------------
    # Load alpha
    movsd   16(%rsp), %xmm0
    vbroadcastsd %xmm0, %ymm0         # ymm0 = alpha

    testq   %r12, %r12
    jle     step3_done

    xorq    %rdi, %rdi        # i = 0
step3_outer_loop:
    # Initialize accumulator for dot product
    vxorpd  %ymm1, %ymm1, %ymm1

    xorq    %rax, %rax        # j = 0
step3_inner_loop:
    # Load A[i][j:j+3]
    leaq    (%r13,%rdi,8), %r9        # row i base
    vmovupd (%r9,%rax,8), %ymm2       # A[i][j:j+3]
    # Load x[j:j+3]
    vmovupd (%rdx,%rax,8), %ymm3      # x[j:j+3]
    # Multiply and accumulate
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $4, %rax
    cmpq    %r12, %rax
    jb      step3_inner_loop

    # Horizontal sum of ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    # Multiply by alpha
    mulsd   %xmm0, %xmm1

    # Add w[i]
    addsd   (%rsi,%rdi,8), %xmm1
    movsd   %xmm1, (%rsi,%rdi,8)

    incq    %rdi
    cmpq    %r12, %rdi
    jb      step3_outer_loop

step3_done:
    # Epilogue
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver

