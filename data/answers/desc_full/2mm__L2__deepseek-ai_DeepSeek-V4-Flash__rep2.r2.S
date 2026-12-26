    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Prologue - save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp           # allocate space for locals

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D

    # Save arguments
    movq    %rdi, -8(%rbp)      # ni
    movq    %rsi, -16(%rbp)     # nj
    movq    %rdx, -24(%rbp)     # nk
    movq    %rcx, -32(%rbp)     # nl
    vmovsd  %xmm0, -40(%rbp)    # alpha
    vmovsd  %xmm1, -48(%rbp)    # beta
    movq    %r8, -56(%rbp)      # tmp
    movq    %r9, -64(%rbp)      # A
    movq    16(%rbp), %r10      # B
    movq    %r10, -72(%rbp)     # save B
    movq    24(%rbp), %r10      # C
    movq    %r10, -80(%rbp)     # save C
    movq    32(%rbp), %r10      # D
    movq    %r10, -88(%rbp)     # save D

    # Step 1: tmp = alpha * A * B   (tmp is ni x nj)
    # Use caller-saved registers for loop counters: rax, rcx, rdx, rsi, rdi
    
    movq    -8(%rbp), %rax      # i = 0
    xorl    %eax, %eax          # i = 0 (clear upper bits)
    
.Li_loop1:
    movq    -8(%rbp), %r10
    cmpq    %r10, %rax
    jge     .Ldone_tmp

    movq    -16(%rbp), %r10
    xorl    %ecx, %ecx          # j = 0
    
.Lj_loop1:
    cmpq    %r10, %rcx
    jge     .Lnext_i1

    # Compute dot product of A[i,:] and B[:,j]
    vxorpd  %xmm2, %xmm2, %xmm2  # accumulator = 0
    movq    -24(%rbp), %r11     # nk
    xorl    %edx, %edx          # k = 0

.Lk_loop1:
    cmpq    %r11, %rdx
    jge     .Lstore_tmp

    # Load A[i][k] = A[i*nk + k]
    movq    %rax, %rsi
    imulq   %r11, %rsi          # i*nk
    addq    %rdx, %rsi          # + k
    movq    -64(%rbp), %rdi     # A base
    vmovsd  (%rdi,%rsi,8), %xmm4

    # Load B[k][j] = B[k*nj + j]
    movq    %rdx, %rdi
    imulq   -16(%rbp), %rdi     # k*nj
    addq    %rcx, %rdi          # + j
    movq    -72(%rbp), %rsi     # B base
    vmovsd  (%rsi,%rdi,8), %xmm5

    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    incq    %rdx
    jmp     .Lk_loop1

.Lstore_tmp:
    # tmp[i][j] = alpha * accumulator
    vmulsd  -40(%rbp), %xmm2, %xmm4
    # Store to tmp[i*nj + j]
    movq    %rax, %rsi
    imulq   -16(%rbp), %rsi     # i*nj
    addq    %rcx, %rsi          # + j
    movq    -56(%rbp), %rdi     # tmp base
    vmovsd  %xmm4, (%rdi,%rsi,8)

    incq    %rcx
    jmp     .Lj_loop1

.Lnext_i1:
    incq    %rax
    jmp     .Li_loop1

.Ldone_tmp:

    # Step 2: D = tmp * C + beta * D   where tmp = alpha A B
    movq    -8(%rbp), %rax
    xorl    %eax, %eax          # i = 0
    
.Li_loop2:
    movq    -8(%rbp), %r10
    cmpq    %r10, %rax
    jge     .Ldone

    movq    -32(%rbp), %r10     # nl
    xorl    %ecx, %ecx          # l = 0
    
.Ll_loop2:
    cmpq    %r10, %rcx
    jge     .Lnext_i2

    # D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]
    # Load D[i][l]
    movq    %rax, %rsi
    imulq   -32(%rbp), %rsi     # i*nl
    addq    %rcx, %rsi          # + l
    movq    -88(%rbp), %rdi     # D base
    vmovsd  (%rdi,%rsi,8), %xmm6
    vmulsd  -48(%rbp), %xmm6, %xmm6   # beta*D[i][l]

    # Compute sum over j
    vxorpd  %xmm7, %xmm7, %xmm7
    movq    -16(%rbp), %r11     # nj
    xorl    %edx, %edx          # j = 0

.Lj_loop2:
    cmpq    %r11, %rdx
    jge     .Lstore_D

    # Load tmp[i][j]
    movq    %rax, %rsi
    imulq   -16(%rbp), %rsi     # i*nj
    addq    %rdx, %rsi          # + j
    movq    -56(%rbp), %rdi     # tmp base
    vmovsd  (%rdi,%rsi,8), %xmm8

    # Load C[j][l]
    movq    %rdx, %rdi
    imulq   -32(%rbp), %rdi     # j*nl
    addq    %rcx, %rdi          # + l
    movq    -80(%rbp), %rsi     # C base
    vmovsd  (%rsi,%rdi,8), %xmm9

    vmulsd  %xmm8, %xmm9, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7

    incq    %rdx
    jmp     .Lj_loop2

.Lstore_D:
    vaddsd  %xmm7, %xmm6, %xmm6   # beta*D[i][l] + sum
    # Store back to D[i][l]
    movq    %rax, %rsi
    imulq   -32(%rbp), %rsi     # i*nl
    addq    %rcx, %rsi          # + l
    movq    -88(%rbp), %rdi     # D base
    vmovsd  %xmm6, (%rdi,%rsi,8)

    incq    %rcx
    jmp     .Ll_loop2

.Lnext_i2:
    incq    %rax
    jmp     .Li_loop2

.Ldone:
    # Epilogue
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
