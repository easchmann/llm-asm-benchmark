.section .rodata
.align 32
const_0_125:
    .double 0.125, 0.125, 0.125, 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Allocate stack space for n-2 and n-1
    subq    $16, %rsp
    movq    %rsi, (%rsp)        # n
    subq    $2, (%rsp)          # n-2
    movq    %rsi, 8(%rsp)       # n
    subq    $1, 8(%rsp)         # n-1

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # half_steps = 2 * tsteps
    shlq    $1, %rdi

    # r15 = 8 * n * n (bytes per i-plane)
    movq    %rsi, %rax
    imulq   %rsi, %rax          # n*n
    shlq    $3, %rax            # 8*n*n
    movq    %rax, %r15

    # r11 = vector_end_k = 1 + ((n-2) & -4)
    movq    %rsi, %rax
    subq    $2, %rax            # n-2
    andq    $-4, %rax           # (n-2) & -4
    addq    $1, %rax            # +1
    movq    %rax, %r11

    # Load 0.125 into ymm15 (broadcast)
    vmovaps const_0_125(%rip), %ymm15

.half_step_loop:
    testq   %rdi, %rdi
    jz      .end_half_steps

    # centre_i1 = src + r15 + rsi*8  (i=1, j=1)
    movq    %rdx, %rax
    leaq    (%rax,%r15,%rsi,8), %rax
    movq    %rax, %r10          # save centre_i1 in r10

    movq    $1, %r8             # i = 1

.i_loop:
    # Compare i with n-2 (stored at 8(%rsp) because we pushed r10 below)
    movq    8(%rsp), %rax
    cmpq    %rax, %r8
    jg      .end_i_loop

    pushq   %r10                # save centre_i1 across j loop
    movq    %r10, %rax          # centre for j=1
    movq    $1, %r9             # j = 1

.j_loop:
    # Compare j with n-2
    movq    8(%rsp), %rcx
    cmpq    %rcx, %r9
    jg      .end_j_loop

    # Set up line pointers for this (i,j)
    # rax = centre line (source)
    # r14 = destination line = rcx (dst base) + (rax - rdx)
    movq    %rcx, %r14
    subq    %rdx, %r14
    addq    %rax, %r14
    leaq    -(%rax,%r15), %rbx      # i-1 line
    leaq    (%rax,%r15), %rbp       # i+1 line
    leaq    -(%rax,%rsi,8), %r12    # j-1 line
    leaq    (%rax,%rsi,8), %r13     # j+1 line

    # k loop
    movq    $1, %r10                # k = 1

.vector_loop:
    cmpq    %r11, %r10
    jge     .scalar_loop

    # Vector body (4 doubles)
    vmovupd (%rax,%r10,8), %ymm0            # c
    vaddpd  %ymm0, %ymm0, %ymm4             # 2*c

    vmovupd (%rbp,%r10,8), %ymm1            # i+1
    vsubpd  %ymm4, %ymm1, %ymm1             # d_i = i+1 - 2*c
    vmovupd (%rbx,%r10,8), %ymm2            # i-1
    vaddpd  %ymm2, %ymm1, %ymm1             # d_i += i-1

    vmovupd (%r13,%r10,8), %ymm2            # j+1
    vsubpd  %ymm4, %ymm2, %ymm2             # d_j = j+1 - 2*c
    vmovupd (%r12,%r10,8), %ymm3            # j-1
    vaddpd  %ymm3, %ymm2, %ymm2             # d_j += j-1

    vmovupd 32(%rax,%r10,8), %ymm3          # k+1 (4*8=32)
    vsubpd  %ymm4, %ymm3, %ymm3             # d_k = k+1 - 2*c
    vmovupd -32(%rax,%r10,8), %ymm4         # k-1
    vaddpd  %ymm4, %ymm3, %ymm3             # d_k += k-1

    vaddpd  %ymm1, %ymm2, %ymm1             # d_i + d_j
    vaddpd  %ymm3, %ymm1, %ymm1             # sum = d_i + d_j + d_k
    vmulpd  %ymm15, %ymm1, %ymm1            # 0.125 * sum
    vaddpd  %ymm0, %ymm1, %ymm1             # c + 0.125*sum
    vmovupd %ymm1, (%r14,%r10,8)            # store

    addq    $4, %r10
    jmp     .vector_loop

.scalar_loop:
    # Scalar loop bound: k < n-1 (stored at 16(%rsp) because of pushed r10)
    movq    16(%rsp), %rcx
    cmpq    %rcx, %r10
    jge     .end_k_loop

    # Scalar body (1 double)
    vmovsd  (%rax,%r10,8), %xmm0            # c
    vaddsd  %xmm0, %xmm0, %xmm1             # 2*c

    vmovsd  (%rbp,%r10,8), %xmm2            # i+1
    vsubsd  %xmm1, %xmm2, %xmm2             # d_i = i+1 - 2*c
    vmovsd  (%rbx,%r10,8), %xmm3            # i-1
    vaddsd  %xmm3, %xmm2, %xmm2             # d_i += i-1

    vmovsd  (%r13,%r10,8), %xmm3            # j+1
    vsubsd  %xmm1, %xmm3, %xmm3             # d_j = j+1 - 2*c
    vmovsd  (%r12,%r10,8), %xmm4            # j-1
    vaddsd  %xmm4, %xmm3, %xmm3             # d_j += j-1

    vmovsd  8(%rax,%r10,8), %xmm4           # k+1
    vsubsd  %xmm1, %xmm4, %xmm4             # d_k = k+1 - 2*c
    vmovsd  -8(%rax,%r10,8), %xmm5          # k-1
    vaddsd  %xmm5, %xmm4, %xmm4             # d_k += k-1

    vaddsd  %xmm2, %xmm3, %xmm2             # d_i + d_j
    vaddsd  %xmm4, %xmm2, %xmm2             # sum
    vmulsd  %xmm15, %xmm2, %xmm2            # 0.125 * sum
    vaddsd  %xmm0, %xmm2, %xmm2             # c + 0.125*sum
    vmovsd  %xmm2, (%r14,%r10,8)            # store

    incq    %r10
    jmp     .scalar_loop

.end_k_loop:
    # Next j
    addq    $8, %rax                # centre += n*8 (since rsi*8, but we need n*8? Wait: centre offset for next j is +n*8? Actually layout: (i*n + j)*n + k. For fixed i, incrementing j by 1 adds n to the index, so byte offset + n*8. We have rsi = n, so add rsi*8. But we used addq $8? That's wrong. Should be addq %rsi*8. Let's fix: leaq (%rax,%rsi,8), %rax. But we can't use leaq with three operands. We'll do addq %rsi, %rax? No, need *8. We'll use leaq (%rax,%rsi,8), %rax.
    # Correction:
    leaq    (%rax,%rsi,8), %rax     # centre += n*8
    incq    %r9
    jmp     .j_loop

.end_j_loop:
    popq    %r10                    # restore centre_i1
    addq    %r15, %r10              # centre_i1 += 8*n*n for next i
    incq    %r8
    jmp     .i_loop

.end_i_loop:
    # Swap src and dst
    movq    %rdx, %rax
    movq    %rcx, %rdx
    movq    %rax, %rcx

    decq    %rdi
    jnz     .half_step_loop

.end_half_steps:
    # Epilogue
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

.size heat3d, .-heat3d
