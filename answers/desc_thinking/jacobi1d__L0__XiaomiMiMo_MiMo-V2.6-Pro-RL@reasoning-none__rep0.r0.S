    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # System V args:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    movq    %rdi, %r8           # tsteps
    movq    %rsi, %r9           # n
    movq    %rdx, %r10          # A
    movq    %rcx, %r11          # B

    # compute n - 2 -> i_end
    movq    %r9, %rax
    subq    $2, %rax
    movq    %rax, %r12          # r12 = n-2

    cmpq    $1, %r12
    jle     .Ldone              # if n-2 < 2, no interior points to write

    movq    $3, %rax
    vcvtsi2sdq %rax, %xmm7, %xmm7
    vbroadcastsd %xmm7, %ymm7   # ymm7 = [3.0, 3.0, 3.0, 3.0]
    vpcmpeqd %ymm6, %ymm6, %ymm6  # ymm6 = all ones
    vpsrlq  $128, %ymm6, %ymm6  # zero upper quad words of ymm6 for blend
    # Actually simpler: create constant 1.0 for use in division as multiplier? 
    # Instead compute reciprocal of 3.0 and multiply.
    movq    $3, %rax
    vcvtsi2sdq %rax, %xmm8, %xmm8
    movq    $1, %rax
    vcvtsi2sdq %rax, %xmm9, %xmm9
    vdivsd  %xmm8, %xmm9, %xmm10  # xmm10 = 1.0 / 3.0
    vbroadcastsd %xmm10, %ymm10    # ymm10 = (1/3)

    # Loop for each timestep
    movq    $0, %rbx            # t = 0
.Ltstep_loop:
    cmpq    %r8, %rbx
    jge     .Ldone

    # ---- First sweep: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ----
    movq    $1, %r13            # i = 1
.Lsweep_b:
    cmpq    %r12, %r13
    jge     .Lsweep_b_done

    # Determine remaining length for vectorization
    movq    %r12, %rax
    subq    %r13, %rax
    cmpq    $4, %rax
    jl      .Lscalar_b

    vmovupd (%r10,%r13,8), %ymm0        # ymm0 = A[i   .. i+3]
    vmovupd -8(%r10,%r13,8), %ymm1      # ymm1 = A[i-1 .. i+2]
    vmovupd 8(%r10,%r13,8), %ymm2       # ymm2 = A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm3         # ymm3 = A[i-1]+A[i]
    vaddpd  %ymm2, %ymm3, %ymm3         # ymm3 = A[i-1]+A[i]+A[i+1]
    vmulpd  %ymm10, %ymm3, %ymm3        # ymm3 = (A[i-1]+A[i]+A[i+1]) * (1/3)
    vmovupd %ymm3, (%r11,%r13,8)

    addq    $4, %r13
    jmp     .Lsweep_b

.Lscalar_b:
    cmpq    %r12, %r13
    jge     .Lsweep_b_done

    vmovsd  -8(%r10,%r13,8), %xmm0
    vmovsd  (%r10,%r13,8), %xmm1
    vmovsd  8(%r10,%r13,8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmulsd  %xmm10, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%r13,8)

    addq    $1, %r13
    jmp     .Lscalar_b

.Lsweep_b_done:

    # ---- Second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ----
    movq    $1, %r14            # i = 1
.Lsweep_a:
    cmpq    %r12, %r14
    jge     .Lsweep_a_done

    movq    %r12, %rax
    subq    %r14, %rax
    cmpq    $4, %rax
    jl      .Lscalar_a

    vmovupd (%r11,%r14,8), %ymm0
    vmovupd -8(%r11,%r14,8), %ymm1
    vmovupd 8(%r11,%r14,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm10, %ymm3, %ymm3
    vmovupd %ymm3, (%r10,%r14,8)

    addq    $4, %r14
    jmp     .Lsweep_a

.Lscalar_a:
    cmpq    %r12, %r14
    jge     .Lsweep_a_done

    vmovsd  -8(%r11,%r14,8), %xmm0
    vmovsd  (%r11,%r14,8), %xmm1
    vmovsd  8(%r11,%r14,8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmulsd  %xmm10, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r14,8)

    addq    $1, %r14
    jmp     .Lscalar_a

.Lsweep_a_done:
    addq    $1, %rbx
    jmp     .Ltstep_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi1d, .-jacobi1d
