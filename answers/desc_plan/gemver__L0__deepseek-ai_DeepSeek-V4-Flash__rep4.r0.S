.globl gemver
.text

gemver:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments
    movq    8(%rsp), %r10    # w
    movq    16(%rsp), %r11   # x
    movq    24(%rsp), %r12   # y
    movq    32(%rsp), %r13   # z

    # Keep n in %rdi, A in %rsi, u1 in %rdx, v1 in %rcx, u2 in %r8, v2 in %r9
    # alpha in %xmm0, beta in %xmm1

    # Set up constants
    movq    %rdi, %rbp       # save n in %rbp (callee-saved)
    shlq    $3, %rdi         # n*8 bytes
    # %rdi now holds n*8, used for stride calculations
    # But we need n for loop bounds, so save n separately
    movq    %rbp, %rax       # n
    movq    %rax, %r14       # i counter (outer loops)
    xorq    %r14, %r14       # i = 0

    # Phase 1: A update
phase1_outer:
    cmpq    %rbp, %r14       # i < n?
    jae     phase1_done

    # Compute row start: A + i*n*8
    movq    %r14, %rax
    imulq   %rdi, %rax       # i * n*8
    leaq    (%rsi,%rax), %r15  # row_ptr = A + i*n*8

    # Load u1[i], u2[i]
    movq    %rdx, %rax       # u1
    leaq    (%rax,%r14,8), %rax   # &u1[i]
    vbroadcastsd (%rax), %ymm8    # u1[i] broadcast
    movq    %r8, %rax        # u2
    leaq    (%rax,%r14,8), %rax   # &u2[i]
    vbroadcastsd (%rax), %ymm9    # u2[i] broadcast

    # Inner j loop: j = 0
    xorq    %r15, %r15

    # Check if n >= 4
    cmpq    $4, %rbp
    jl      phase1_scalar_tail

phase1_vector_loop:
    # Ensure we have at least 4 elements remaining
    cmpq    %rbp, %r15
    jge     phase1_scalar_tail
    movq    %rbp, %rax
    subq    %r15, %rax
    cmpq    $4, %rax
    jl      phase1_scalar_tail

    # j_byte = j*8
    movq    %r15, %rax
    shlq    $3, %rax

    # v1[j..j+3], v2[j..j+3]
    vmovupd (%rcx,%rax), %ymm10
    vmovupd (%r9,%rax), %ymm11

    # t1 = u1[i] * v1[j]
    vmulpd  %ymm8, %ymm10, %ymm12
    # t2 = u2[i] * v2[j]
    vmulpd  %ymm9, %ymm11, %ymm13

    # sum = t1 + t2
    vaddpd  %ymm12, %ymm13, %ymm14

    # A[i*n+j] += sum
    vmovupd (%r15,%rsi,%rax), %ymm15
    vaddpd  %ymm14, %ymm15, %ymm15
    vmovupd %ymm15, (%r15,%rsi,%rax)

    addq    $4, %r15
    jmp     phase1_vector_loop

phase1_scalar_tail:
    # Scalar loop for remaining j
phase1_scalar_tail_loop:
    cmpq    %rbp, %r15
    jge     phase1_inner_done

    # Compute j*8
    movq    %r15, %rax
    shlq    $3, %rax

    # load v1[j], v2[j]
    movsd   (%rcx,%rax), %xmm2
    movsd   (%r9,%rax), %xmm3

    # t1 = u1[i] * v1[j]
    movsd   %xmm8, %xmm4     # extract lower bit of u1[i]
    mulsd   %xmm2, %xmm4
    # t2 = u2[i] * v2[j]
    movsd   %xmm9, %xmm5
    mulsd   %xmm3, %xmm5

    # sum = t1 + t2
    addsd   %xmm5, %xmm4

    # A[i*n+j] += sum
    movsd   (%r15,%rsi,%rax), %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%r15,%rsi,%rax)

    incq    %r15
    jmp     phase1_scalar_tail_loop

phase1_inner_done:
    incq    %r14
    jmp     phase1_outer

phase1_done:

    # Phase 2: x update (x[i] += beta * sum_j A[j*n+i] * y[j])
    # We use scalar due to stride access
    movq    %rbp, %rax
    shlq    $3, %rax         # n*8
    movq    %rax, %r15       # row_stride bytes

    # Broadcast beta to scalar
    # beta is in %xmm1

    xorq    %r14, %r14       # i = 0
phase2_outer:
    cmpq    %rbp, %r14
    jae     phase2_done

    # x[i] initial
    leaq    (%r11,%r14,8), %rax
    movsd   (%rax), %xmm10   # x[i]

    xorq    %rbx, %rbx       # j = 0
phase2_inner:
    cmpq    %rbp, %rbx
    jge     phase2_inner_done

    # A[j*n + i]
    movq    %rbx, %rax
    imulq   %rbp, %rax       # j*n
    addq    %r14, %rax       # j*n + i
    shlq    $3, %rax
    movsd   (%rsi,%rax), %xmm2  # A[j*n+i]

    # y[j]
    movq    %rbx, %rcx
    shlq    $3, %rcx
    movsd   (%r12,%rcx), %xmm3  # y[j]

    # beta * A[j*n+i] * y[j]
    mulsd   %xmm1, %xmm2
    mulsd   %xmm3, %xmm2

    # x[i] += ...
    addsd   %xmm2, %xmm10

    incq    %rbx
    jmp     phase2_inner

phase2_inner_done:
    # store x[i]
    leaq    (%r11,%r14,8), %rax
    movsd   %xmm10, (%rax)

    incq    %r14
    jmp     phase2_outer

phase2_done:

    # Phase 3: x[i] += z[i]
    # Vectorized if n >= 4
    cmpq    $4, %rbp
    jl      phase3_scalar

    xorq    %r14, %r14       # i = 0
phase3_vector_loop:
    cmpq    %rbp, %r14
    jge     phase3_done
    movq    %rbp, %rax
    subq    %r14, %rax
    cmpq    $4, %rax
    jl      phase3_scalar_tail

    # Load x[i..i+3], z[i..i+3]
    leaq    (%r11,%r14,8), %rax
    vmovupd (%rax), %ymm2
    leaq    (%r13,%r14,8), %rax
    vmovupd (%rax), %ymm3

    vaddpd  %ymm2, %ymm3, %ymm4
    vmovupd %ymm4, (%rax)

    addq    $4, %r14
    jmp     phase3_vector_loop

phase3_scalar_tail:
    # Scalar tail
phase3_scalar_tail_loop:
    cmpq    %rbp, %r14
    jge     phase3_done
    leaq    (%r11,%r14,8), %rax
    movsd   (%rax), %xmm2
    leaq    (%r13,%r14,8), %rax
    movsd   (%rax), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rax)
    incq    %r14
    jmp     phase3_scalar_tail_loop

phase3_scalar_loop:
    # Fully scalar (n < 4)
    xorq    %r14, %r14
phase3_scalar_loop_begin:
    cmpq    %rbp, %r14
    jge     phase3_done
    leaq    (%r11,%r14,8), %rax
    movsd   (%rax), %xmm2
    leaq    (%r13,%r14,8), %rax
    movsd   (%rax), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rax)
    incq    %r14
    jmp     phase3_scalar_loop_begin

phase3_done:

    # Phase 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    # Vectorize over j with reduction per row

    # Broadcast alpha to ymm0 (we need alpha multiple times)
    vbroadcastsd %xmm0, %ymm7

    xorq    %r14, %r14       # i = 0
phase4_outer:
    cmpq    %rbp, %r14
    jae     phase4_done

    # w[i] initial (will accumulate)
    leaq    (%r10,%r14,8), %rax
    movsd   (%rax), %xmm10   # w[i]

    # row start pointer = A + i*n*8
    movq    %r14, %rax
    imulq   %rdi, %rax       # i * n*8
    leaq    (%rsi,%rax), %r15  # row_ptr

    # Inner j loop
    xorq    %rbx, %rbx       # j = 0

    # Check if we can vectorize
    cmpq    $4, %rbp
    jl      phase4_scalar_tail

phase4_vector_loop:
    # Ensure 4 elements remain
    movq    %rbp, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jl      phase4_scalar_tail

    # j_byte = j*8
    movq    %rbx, %rax
    shlq    $3, %rax

    # Load A[i*n+j..j+3]
    vmovupd (%r15,%rax), %ymm2
    # Load x[j..j+3]
    vmovupd (%r11,%rax), %ymm3

    # alpha * A * x[j]
    vmulpd  %ymm7, %ymm2, %ymm4
    vmulpd  %ymm4, %ymm3, %ymm4

    # Accumulate: use ymm10 as accumulator, but we need reduction at end
    vaddpd  %ymm4, %ymm10, %ymm10

    addq    $4, %rbx
    jmp     phase4_vector_loop

phase4_scalar_tail:
    # Scalar loop for remaining
phase4_scalar_tail_loop:
    cmpq    %rbp, %rbx
    jge     phase4_reduce

    # A[i*n+j]
    movq    %rbx, %rax
    shlq    $3, %rax
    movsd   (%r15,%rax), %xmm2
    # x[j]
    movsd   (%r11,%rax), %xmm3

    # alpha * A * x
    mulsd   %xmm0, %xmm2
    mulsd   %xmm3, %xmm2

    addsd   %xmm2, %xmm10

    incq    %rbx
    jmp     phase4_scalar_tail_loop

phase4_reduce:
    # If we used vector, reduce ymm10 to scalar
    # Check if we did vector (n >= 4 implied, but check)
    cmpq    $4, %rbp
    jl      phase4_store

    # Extract high 128 bits to low
    vextractf128 $1, %ymm10, %xmm11
    vaddpd  %xmm10, %xmm11, %xmm10

    # Now sum the 2 doubles in xmm10
    vpermilpd $1, %xmm10, %xmm11
    vaddsd  %xmm10, %xmm11, %xmm10

phase4_store:
    # Store w[i]
    leaq    (%r10,%r14,8), %rax
    movsd   %xmm10, (%rax)

    incq    %r14
    jmp     phase4_outer

phase4_done:

    # Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
