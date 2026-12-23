    .section .rodata
    .p2align 3
.LC_eighth:
    .double 0.125

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    # Optional guards for arguments outside the stated contract.
    testq   %rdi, %rdi
    jle     .Lheat3d_early_return
    cmpq    $3, %rsi
    jl      .Lheat3d_early_return

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r13 = remaining time steps, r14 = A, r15 = B.
    movq    %rdi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    # rbx = row stride (8*n), rbp = plane stride (8*n*n).
    leaq    0(,%rsi,8), %rbx
    movq    %rbx, %rbp
    imulq   %rsi, %rbp

    # Exclusive upper bound for i, j, and scalar k: n-1.
    leaq    -1(%rsi), %rdx

    # Ksplit = 1 + 4*floor((n-2)/4).
    leaq    -2(%rsi), %rax
    shrq    $2, %rax
    shlq    $2, %rax
    incq    %rax
    movq    %rax, %rcx

    vbroadcastsd .LC_eighth(%rip), %ymm15

.Ltime_loop:
    # Every time step starts with the A-to-B sweep.
    movq    %r14, %r8
    movq    %r15, %r9

.Lsweep_start:
    movq    $1, %rdi                  # i = 1

.Li_loop:
    # Row offset for (i,1): i*plane_stride + row_stride.
    movq    %rdi, %r11
    imulq   %rbp, %r11
    addq    %rbx, %r11
    movq    $1, %rsi                  # j = 1

.Lj_loop:
    movq    $1, %r10                  # k = 1

.Lvector_k_test:
    cmpq    %rcx, %r10
    jge     .Lscalar_k_test

    # rax = byte offset of (i,j,k), r12 = source center pointer.
    movq    %r10, %rax
    shlq    $3, %rax
    addq    %r11, %rax
    movq    %r8, %r12
    addq    %rax, %r12

    vmovupd (%r12), %ymm0             # center values
    vaddpd  %ymm0, %ymm0, %ymm1       # twice the center values
    vmovapd %ymm0, %ymm2              # result starts with center

    # i-direction contribution.
    addq    %rbp, %r12
    vmovupd (%r12), %ymm3             # A[i+1][j][k]
    vsubpd  %ymm1, %ymm3, %ymm3
    subq    %rbp, %r12
    subq    %rbp, %r12
    vmovupd (%r12), %ymm4             # A[i-1][j][k]
    vaddpd  %ymm4, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    %rbp, %r12                # restore center pointer

    # j-direction contribution.
    addq    %rbx, %r12
    vmovupd (%r12), %ymm3             # A[i][j+1][k]
    vsubpd  %ymm1, %ymm3, %ymm3
    subq    %rbx, %r12
    subq    %rbx, %r12
    vmovupd (%r12), %ymm4             # A[i][j-1][k]
    vaddpd  %ymm4, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    %rbx, %r12                # restore center pointer

    # k-direction contribution.
    vmovupd 8(%r12), %ymm3            # A[i][j][k+1]
    vsubpd  %ymm1, %ymm3, %ymm3
    vmovupd -8(%r12), %ymm4           # A[i][j][k-1]
    vaddpd  %ymm4, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    vmovupd %ymm2, (%r9,%rax)

    addq    $4, %r10
    jmp     .Lvector_k_test

.Lscalar_k_test:
    cmpq    %rdx, %r10
    jge     .Lrow_done

    movq    %r10, %rax
    shlq    $3, %rax
    addq    %r11, %rax
    movq    %r8, %r12
    addq    %rax, %r12

    vmovsd  (%r12), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1
    vmovapd %xmm0, %xmm2

    # Scalar i-direction contribution.
    addq    %rbp, %r12
    vmovsd  (%r12), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    subq    %rbp, %r12
    subq    %rbp, %r12
    vmovsd  (%r12), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    %rbp, %r12

    # Scalar j-direction contribution.
    addq    %rbx, %r12
    vmovsd  (%r12), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    subq    %rbx, %r12
    subq    %rbx, %r12
    vmovsd  (%r12), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    %rbx, %r12

    # Scalar k-direction contribution.
    vmovsd  8(%r12), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vmovsd  -8(%r12), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    vmovsd  %xmm2, (%r9,%rax)

    incq    %r10
    jmp     .Lscalar_k_test

.Lrow_done:
    addq    %rbx, %r11                # advance to the next j row
    incq    %rsi
    cmpq    %rdx, %rsi
    jl      .Lj_loop

    incq    %rdi
    cmpq    %rdx, %rdi
    jl      .Li_loop

    # If the source was A, run the B-to-A sweep; otherwise finish
    # this time step.
    cmpq    %r14, %r8
    jne     .Ltime_step_done
    movq    %r15, %r8
    movq    %r14, %r9
    jmp     .Lsweep_start

.Ltime_step_done:
    decq    %r13
    jnz     .Ltime_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.Lheat3d_early_return:
    ret

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
