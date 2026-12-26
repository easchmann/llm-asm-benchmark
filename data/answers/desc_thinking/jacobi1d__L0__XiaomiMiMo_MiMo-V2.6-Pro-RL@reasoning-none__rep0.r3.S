    .text
    .globl jacobi1d
    .type jacobi1d, @function
    .align 16
jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    movq    %rdi, %r8           # tsteps
    movq    %rsi, %r9           # n
    movq    %rdx, %r10          # A
    movq    %rcx, %r11          # B

    # i_end = n - 1 (loop i in [1, n-1))
    movq    %r9, %r12
    subq    $1, %r12            # r12 = n-1

    cmpq    $1, %r12
    jle     .Ldone

    # build constants
    movq    $0x4008000000000000, %rax   # 3.0 as double
    movq    %rax, %xmm3         # xmm3 = 3.0 (scalar)
    vbroadcastsd %xmm3, %ymm3   # ymm3 = [3.0 x4]
    movq    %rax, %xmm5
    vbroadcastsd %xmm5, %xmm5   # xmm5 = [3.0 x2] (just low lane used)

    movq    $0, %rbx            # t = 0
.Lt:
    cmpq    %r8, %rbx
    jge     .Ldone

    # ---- sweep 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 ----
    movq    $1, %r13            # i = 1
.Lb:
    cmpq    %r13, %r12
    jle     .Lb_done

    movq    %r12, %rax
    subq    %r13, %rax          # remaining = (n-1) - i
    cmpq    $4, %rax
    jl      .Lb_scalar

    # vector: process 4 at a time
    vmovupd -8(%r10,%r13,8), %ymm0    # A[i-1 .. i+2]
    vmovupd   (%r10,%r13,8), %ymm1    # A[i   .. i+3]
    vmovupd  8(%r10,%r13,8), %ymm2    # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vdivpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%r13,8)
    addq    $4, %r13
    jmp     .Lb

.Lb_scalar:
    cmpq    %r13, %r12
    jle     .Lb_done

    vmovsd  -8(%r10,%r13,8), %xmm0
    vmovsd    (%r10,%r13,8), %xmm1
    vmovsd   8(%r10,%r13,8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vdivsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%r13,8)
    addq    $1, %r13
    jmp     .Lb_scalar
.Lb_done:

    # ---- sweep 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 ----
    movq    $1, %r14            # i = 1
.La:
    cmpq    %r14, %r12
    jle     .La_done

    movq    %r12, %rax
    subq    %r14, %rax
    cmpq    $4, %rax
    jl      .La_scalar

    vmovupd -8(%r11,%r14,8), %ymm0
    vmovupd   (%r11,%r14,8), %ymm1
    vmovupd  8(%r11,%r14,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vdivpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r10,%r14,8)
    addq    $4, %r14
    jmp     .La

.La_scalar:
    cmpq    %r14, %r12
    jle     .La_done

    vmovsd  -8(%r11,%r14,8), %xmm0
    vmovsd    (%r11,%r14,8), %xmm1
    vmovsd   8(%r11,%r14,8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vdivsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%r14,8)
    addq    $1, %r14
    jmp     .La_scalar
.La_done:

    addq    $1, %rbx
    jmp     .Lt

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi1d, .-jacobi1d
