.globl gemver
.text

gemver:
    # System V calling convention:
    # rdi = n, rsi = alpha, rdx = beta, rcx = A
    # r8 = u1, r9 = v1, 8(%rsp) = u2, 16(%rsp) = v2
    # 24(%rsp) = w, 32(%rsp) = x, 40(%rsp) = y, 48(%rsp) = z
    
    push %rbp
    movq %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    subq $8, %rsp          # stack aligned to 16 bytes
    
    # Save arguments in callee-saved registers
    movq %rdi, %r10         # r10 = n
    movq %rcx, %r12         # r12 = A
    movq %r8, %r13          # r13 = u1
    movq %r9, %r14          # r14 = v1
    
    # Load alpha and beta into xmm registers
    vmovq %rsi, %xmm8       # alpha
    vmovq %rdx, %xmm9       # beta
    
    # Load stack arguments
    movq 16(%rbp), %r15     # r15 = u2
    movq 24(%rbp), %rbx     # rbx = v2
    movq 32(%rbp), %rcx     # rcx = w
    movq 40(%rbp), %rdx     # rdx = x
    movq 48(%rbp), %rsi     # rsi = y
    movq 56(%rbp), %rdi     # rdi = z
    
    # Save pointers on stack for later use
    push %rcx               # w at -8(%rbp)
    push %rdx               # x at -16(%rbp)
    push %rsi               # y at -24(%rbp)
    push %rdi               # z at -32(%rbp)
    
    # ------------------------------------------------------------
    # Phase 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------
    xorq %rcx, %rcx         # i = 0 (row)
.L1_outer:
    cmp %r10, %rcx
    jge .L1_done
    
    # load u1[i] and u2[i]
    movq %rcx, %r8
    shlq $3, %r8            # i*8
    movq %r13, %r9
    addq %r8, %r9
    vmovsd (%r9), %xmm0     # u1[i]
    movq %r15, %r9
    addq %r8, %r9
    vmovsd (%r9), %xmm2     # u2[i]
    
    # Broadcast them
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm2, %ymm2
    
    # row base pointer
    movq %rcx, %r8
    imulq %r10, %r8
    shlq $3, %r8            # (i*n)*8
    addq %r12, %r8          # ptr to A[i][0]
    
    # j = 0
    xorq %r9, %r9           # j
.L1_inner:
    cmp %r10, %r9
    jge .L1_inner_done
    
    # check if we can do 8 elements at once
    movq %r10, %r11
    subq %r9, %r11          # remaining
    cmpq $8, %r11
    jl .L1_scalar
    
    # Process 8 doubles
    movq %r9, %r11
    shlq $3, %r11
    # load v1[j..j+7]
    movq %r14, %rbx
    addq %r11, %rbx
    vmovupd (%rbx), %ymm1   # v1[j..j+7]
    # load v2[j..j+7]
    movq %rbx, %r11         # save pointer
    movq 24(%rbp), %rbx
    addq %r11, %rbx
    vmovupd (%rbx), %ymm3   # v2[j..j+7]
    
    # compute u1[i]*v1[j] + u2[i]*v2[j]
    vmulpd %ymm0, %ymm1, %ymm1
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm1, %ymm3, %ymm1
    
    # load old A values
    movq %r8, %rbx
    addq %r11, %rbx
    vmovupd (%rbx), %ymm4
    vaddpd %ymm4, %ymm1, %ymm4
    vmovupd %ymm4, (%rbx)
    
    addq $8, %r9
    jmp .L1_inner
    
.L1_scalar:
    # handle remaining elements (<8)
    movq %r9, %r11
    shlq $3, %r11
    movq %r14, %rbx
    addq %r11, %rbx
    vmovsd (%rbx), %xmm1    # v1[j]
    movq %r11, %r8
    movq 24(%rbp), %rbx
    addq %r8, %rbx
    vmovsd (%rbx), %xmm3    # v2[j]
    vmulpd %xmm0, %xmm1, %xmm1
    vmulpd %xmm2, %xmm3, %xmm3
    vaddpd %xmm1, %xmm3, %xmm1
    movq %r8, %rbx
    addq %r11, %rbx
    vmovsd (%rbx), %xmm4
    vaddpd %xmm4, %xmm1, %xmm4
    vmovsd %xmm4, (%rbx)
    incq %r9
    cmp %r10, %r9
    jl .L1_scalar
    jmp .L1_inner_done
    
.L1_inner_done:
    incq %rcx
    jmp .L1_outer
.L1_done:

    # ------------------------------------------------------------
    # Phase 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    # ------------------------------------------------------------
    # Load y pointer from stack
    movq -24(%rbp), %rsi    # y
    
    # For each i
    xorq %rcx, %rcx         # i = 0
.L2_outer:
    cmp %r10, %rcx
    jge .L2_done
    vxorpd %xmm0, %xmm0, %xmm0    # sum = 0.0
    xorq %r9, %r9           # j = 0
.L2_inner:
    cmp %r10, %r9
    jge .L2_inner_done
    # compute A[j*n+i]
    movq %r9, %r8
    imulq %r10, %r8
    addq %rcx, %r8
    shlq $3, %r8
    movq %r12, %rbx
    addq %r8, %rbx
    vmovsd (%rbx), %xmm1    # A[j*n+i]
    # y[j]
    movq %r9, %r8
    shlq $3, %r8
    movq %rsi, %rbx
    addq %r8, %rbx
    vmovsd (%rbx), %xmm2    # y[j]
    vmulpd %xmm1, %xmm2, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    incq %r9
    jmp .L2_inner
.L2_inner_done:
    # sum = beta * sum
    vmulpd %xmm9, %xmm0, %xmm0
    # x[i]
    movq %rcx, %r8
    shlq $3, %r8
    movq -16(%rbp), %rbx
    addq %r8, %rbx
    vmovsd (%rbx), %xmm1
    vaddpd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rbx)
    incq %rcx
    jmp .L2_outer
.L2_done:

    # ------------------------------------------------------------
    # Phase 3: x[i] += z[i]
    # ------------------------------------------------------------
    xorq %rcx, %rcx
.L3_loop:
    cmp %r10, %rcx
    jge .L3_done
    movq %rcx, %r8
    shlq $3, %r8
    # x[i]
    movq -16(%rbp), %rbx
    addq %r8, %rbx
    vmovsd (%rbx), %xmm0
    # z[i]
    movq -32(%rbp), %rdi
    addq %r8, %rdi
    vmovsd (%rdi), %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%rbx)
    incq %rcx
    jmp .L3_loop
.L3_done:

    # ------------------------------------------------------------
    # Phase 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    # ------------------------------------------------------------
    # alpha is in xmm8
    xorq %rcx, %rcx         # i = 0
.L4_outer:
    cmp %r10, %rcx
    jge .L4_done
    vxorpd %xmm0, %xmm0, %xmm0  # sum = 0.0
    xorq %r9, %r9           # j = 0
.L4_inner:
    cmp %r10, %r9
    jge .L4_inner_done
    # A[i*n + j]
    movq %rcx, %r8
    imulq %r10, %r8
    addq %r9, %r8
    shlq $3, %r8
    movq %r12, %rbx
    addq %r8, %rbx
    vmovsd (%rbx), %xmm1
    # x[j]
    movq %r9, %r8
    shlq $3, %r8
    movq -16(%rbp), %rbx
    addq %r8, %rbx
    vmovsd (%rbx), %xmm2
    vmulpd %xmm1, %xmm2, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    incq %r9
    jmp .L4_inner
.L4_inner_done:
    # sum = alpha * sum
    vmulpd %xmm8, %xmm0, %xmm0
    # w[i]
    movq %rcx, %r8
    shlq $3, %r8
    movq -8(%rbp), %rbx
    addq %r8, %rbx
    vmovsd (%rbx), %xmm1
    vaddpd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rbx)
    incq %rcx
    jmp .L4_outer
.L4_done:

    # Restore stack
    addq $32, %rsp         # remove saved pointers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
