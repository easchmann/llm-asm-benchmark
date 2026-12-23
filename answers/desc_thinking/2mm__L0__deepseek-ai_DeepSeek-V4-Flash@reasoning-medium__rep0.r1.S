    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Save size arguments in callee-saved registers
    movq    %rdi, %rbx          # ni
    movq    %rsi, %r12          # nj
    movq    %rdx, %r13          # nk
    movq    %rcx, %r14          # nl

    vmovsd  %xmm0, -48(%rbp)    # alpha
    vmovsd  %xmm1, -56(%rbp)    # beta

    # Save pointer arguments on the stack
    movq    16(%rbp), %rax
    movq    %rax, -8(%rbp)      # tmp
    movq    24(%rbp), %rax
    movq    %rax, -16(%rbp)     # A
    movq    32(%rbp), %rax
    movq    %rax, -24(%rbp)     # B
    movq    40(%rbp), %rax
    movq    %rax, -32(%rbp)     # C
    movq    48(%rbp), %rax
    movq    %rax, -40(%rbp)     # D

    # ================= Part 1: tmp = alpha * A * B =================
    xorl    %r15d, %r15d        # i = 0
.L1_outer:
    cmpq    %rbx, %r15
    jge     .L1_done

    # r8 = A + i*nk
    movq    -16(%rbp), %r8
    movq    %r13, %rax
    imulq   %r15, %rax
    leaq    (%r8,%rax,8), %r8

    # rdi = tmp + i*nj
    movq    -8(%rbp), %rdi
    movq    %r12, %rax
    imulq   %r15, %rax
    leaq    (%rdi,%rax,8), %rdi

    # Zero the current tmp row
    xorl    %eax, %eax          # j = 0
.L1_zero:
    cmpq    %r12, %rax
    jge     .L1_zero_done
    movq    $0, (%rdi,%rax,8)
    incq    %rax
    jmp     .L1_zero
.L1_zero_done:

    # k loop
    xorl    %ecx, %ecx          # k = 0
.L1_k:
    cmpq    %r13, %rcx
    jge     .L1_next_i

    # scalar = alpha * A[i*nk + k]
    vmovsd  (%r8,%rcx,8), %xmm0
    vmovsd  -48(%rbp), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm2

    # rsi = B + k*nj
    movq    -24(%rbp), %rsi
    movq    %r12, %rax
    imulq   %rcx, %rax
    leaq    (%rsi,%rax,8), %rsi

    # Vector update over j: tmp[i,j] += scalar * B[k,j]
    xorl    %eax, %eax          # j = 0
    movq    %r12, %rdx
    andq    $-4, %rdx
    cmpq    %rdx, %rax
    jge     .L1_tail

.L1_vec:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vmovupd (%rdi,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jl      .L1_vec

.L1_tail:
    cmpq    %r12, %rax
    jge     .L1_k_inc
.L1_scalar:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%rdi,%rax,8), %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jl      .L1_scalar

.L1_k_inc:
    incq    %rcx
    jmp     .L1_k

.L1_next_i:
    incq    %r15
    jmp     .L1_outer
.L1_done:

    # ============ Part 2: D = beta*D + tmp * C ============
    xorl    %r15d, %r15d        # i = 0
.L2_outer:
    cmpq    %rbx, %r15
    jge     .L2_done

    # rdi = D + i*nl
    movq    -40(%rbp), %rdi
    movq    %r14, %rax
    imulq   %r15, %rax
    leaq    (%rdi,%rax,8), %rdi

    # rsi = tmp + i*nj
    movq    -8(%rbp), %rsi
    movq    %r12, %rax
    imulq   %r15, %rax
    leaq    (%rsi,%rax,8), %rsi

    # Scale D row by beta
    vmovsd  -56(%rbp), %xmm0
    vbroadcastsd %xmm0, %ymm4

    xorl    %eax, %eax          # j = 0
    movq    %r14, %rdx
    andq    $-4, %rdx
    cmpq    %rdx, %rax
    jge     .L2_scale_tail

.L2_scale_vec:
    vmovupd (%rdi,%rax,8), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jl      .L2_scale_vec

.L2_scale_tail:
    cmpq    %r14, %rax
    jge     .L2_scale_done
.L2_scale_scalar:
    vmovsd  (%rdi,%rax,8), %xmm0
    vmovsd  -56(%rbp), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    cmpq    %r14, %rax
    jl      .L2_scale_scalar

.L2_scale_done:

    # k loop over tmp row
    xorl    %ecx, %ecx          # k = 0
.L2_k:
    cmpq    %r12, %rcx
    jge     .L2_next_i

    # scalar = tmp[i,k]
    vmovsd  (%rsi,%rcx,8), %xmm0
    vbroadcastsd %xmm0, %ymm2

    # r8 = C + k*nl
    movq    -32(%rbp), %r8
    movq    %r14, %rax
    imulq   %rcx, %rax
    leaq    (%r8,%rax,8), %r8

    # Update D row: D[j] += tmp[i,k] * C[k,j]
    xorl    %eax, %eax          # j = 0
    movq    %r14, %rdx
    andq    $-4, %rdx
    cmpq    %rdx, %rax
    jge     .L2_tail

.L2_vec:
    vmovupd (%r8,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vmovupd (%rdi,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jl      .L2_vec

.L2_tail:
    cmpq    %r14, %rax
    jge     .L2_k_inc
.L2_scalar:
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%rdi,%rax,8), %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rax,8)
    incq    %rax
    cmpq    %r14, %rax
    jl      .L2_scalar

.L2_k_inc:
    incq    %rcx
    jmp     .L2_k

.L2_next_i:
    incq    %r15
    jmp     .L2_outer
.L2_done:

    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm2, .-mm2
