.section .rodata
.align 32
.LC1_3:
    .double 0.333333333333333314829616256247390992939472198486328125  # 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r14          # tsteps
    movq    %rsi, %r15          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B

    # Broadcast 1/3 to ymm0
    vbroadcastsd .LC1_3(%rip), %ymm0

    # Outer loop over time steps
.Louter:
    testq   %r14, %r14
    jle     .Lend

    # ------------------------------------------------------------
    # Pass 1: compute B from A  (src = A, dst = B)
    # ------------------------------------------------------------
    movq    %r12, %rsi          # src = A
    movq    %r13, %rdi          # dst = B

    movq    $1, %rcx            # i = 1
    movq    %r15, %r8
    subq    $5, %r8             # limit = n - 5
    cmpq    $1, %r8
    jl      .Lpass1_scalar

.Lpass1_vec:
    vmovupd (%rsi,%rcx,8), %ymm1        # src[i]
    vmovupd -8(%rsi,%rcx,8), %ymm2      # src[i-1]
    vmovupd 8(%rsi,%rcx,8), %ymm3       # src[i+1]
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rcx,8)        # dst[i]
    addq    $4, %rcx
    cmpq    %r8, %rcx
    jle     .Lpass1_vec

.Lpass1_scalar:
    movq    %r15, %r9
    subq    $2, %r9             # n-2
    cmpq    %r9, %rcx
    jg      .Lpass1_done

.Lpass1_scalar_loop:
    vmovsd  -8(%rsi,%rcx,8), %xmm1
    vmovsd  (%rsi,%rcx,8), %xmm2
    vmovsd  8(%rsi,%rcx,8), %xmm3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    %r9, %rcx
    jle     .Lpass1_scalar_loop

.Lpass1_done:

    # ------------------------------------------------------------
    # Pass 2: compute A from B  (src = B, dst = A)
    # ------------------------------------------------------------
    movq    %r13, %rsi          # src = B
    movq    %r12, %rdi          # dst = A

    movq    $1, %rcx            # i = 1
    movq    %r15, %r8
    subq    $5, %r8             # limit = n - 5
    cmpq    $1, %r8
    jl      .Lpass2_scalar

.Lpass2_vec:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmovupd -8(%rsi,%rcx,8), %ymm2
    vmovupd 8(%rsi,%rcx,8), %ymm3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rcx,8)
    addq    $4, %rcx
    cmpq    %r8, %rcx
    jle     .Lpass2_vec

.Lpass2_scalar:
    movq    %r15, %r9
    subq    $2, %r9             # n-2
    cmpq    %r9, %rcx
    jg      .Lpass2_done

.Lpass2_scalar_loop:
    vmovsd  -8(%rsi,%rcx,8), %xmm1
    vmovsd  (%rsi,%rcx,8), %xmm2
    vmovsd  8(%rsi,%rcx,8), %xmm3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    %r9, %rcx
    jle     .Lpass2_scalar_loop

.Lpass2_done:

    # Next time step
    decq    %r14
    jne     .Louter

.Lend:
    vzeroupper
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
