.text
.globl syrk
.type syrk, @function

syrk:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Arguments (System V AMD64):
    # %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta
    # %rdx = C, %rcx = A

    mov  %rdi, %r12         # r12 = n
    mov  %rsi, %r13         # r13 = m
    mov  %rdx, %r14         # r14 = C
    mov  %rcx, %r15         # r15 = A
    movapd %xmm0, %xmm2     # xmm2 = alpha (preserve)
    movapd %xmm1, %xmm3     # xmm3 = beta (preserve)

    test %r12, %r12
    jle  .L_done

    xor  %rax, %rax         # i = 0

.L_outer:
    # rax = i
    # Compute &A[i][0] = A + i * m * 8
    mov  %r13, %rbx
    imul %rax, %rbx         # rbx = i * m
    lea  (%r15, %rbx, 8), %r8   # r8 = &A[i][0]

    # Compute &C[i][0] = C + i * n * 8
    mov  %r12, %rbx
    imul %rax, %rbx         # rbx = i * n
    lea  (%r14, %rbx, 8), %r10  # r10 = &C[i][0]

    xor  %rcx, %rcx         # j = 0

.L_inner:
    # rcx = j
    # Compute &A[j][0] = A + j * m * 8
    mov  %r13, %rbx
    imul %rcx, %rbx
    lea  (%r15, %rbx, 8), %r9   # r9 = &A[j][0]

    # ---- Dot product of A[i] (r8) and A[j] (r9), length m ----
    vxorpd %ymm1, %ymm1, %ymm1  # ymm1 = 0 (accumulator)

    mov  %r13, %rdx     # rdx = m
    mov  %r8,  %r11     # r11 = pointer into A[i] row

    # Vector main loop: 8 doubles at a time
    mov  %rdx, %rbx
    shr  $3, %rbx       # rbx = m / 8
    test %rbx, %rbx
    jle  .L_tail

.L_vec:
    vmovapd (%r11), %ymm5
    vmulpd  (%r9), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq $64, %r11
    addq $64, %r9
    decq %rbx
    jne  .L_vec

.L_tail:
    mov  %rdx, %rbx
    andq $7, %rbx       # rbx = m % 8
    test %rbx, %rbx
    jle  .L_reduce

.L_tail_loop:
    movsd (%r11), %xmm0
    mulsd (%r9),  %xmm0
    addsd %xmm0, %xmm1
    addq $8, %r11
    addq $8, %r9
    decq %rbx
    jne  .L_tail_loop

.L_reduce:
    # Reduce ymm1 (8 partial sums) to a single scalar in xmm1
    # ymm1 = [p0, p1, p2, p3, p4, p5, p6, p7]
    vextractf128 $1, %ymm1, %xmm5  # xmm5 = [p4, p5, p6, p7]
    vaddpd   %xmm5, %xmm1, %xmm1  # xmm1 = [p0+p4, p1+p5, p2+p6, p3+p7]
    movapd   %xmm1, %xmm5
    psrldq   $8, %xmm5            # xmm5 = [p1+p5, p2+p6, p3+p7, 0]
    vaddpd   %xmm5, %xmm1, %xmm1  # xmm1 = [s0, s1, s2, s3]
                                    #   s0=(p0+p4)+(p1+p5)
                                    #   s1=(p1+p5)+(p2+p6)
    movapd   %xmm1, %xmm5
    psrldq   $8, %xmm5            # xmm5 = [s1, s2, s3, 0]
    vaddsd   %xmm5, %xmm1, %xmm1  # xmm1[0] = s0+s1 = sum of all 8

    # ---- C[i][j] = beta * C[i][j] + alpha * dot ----
    lea  (%r10, %rcx, 8), %rdx    # rdx = &C[i][j]

    movapd %xmm1, %xmm4           # xmm4 = dot
    mulsd  %xmm2, %xmm4           # xmm4 = alpha * dot
    movsd  (%rdx), %xmm5          # xmm5 = C[i][j]
    mulsd  %xmm3, %xmm5           # xmm5 = beta * C[i][j]
    addsd  %xmm4, %xmm5           # xmm5 = beta*C[i][j] + alpha*dot
    movsd  %xmm5, (%rdx)          # store C[i][j]

    incq %rcx
    cmpq %rax, %rcx
    jbe  .L_inner

.L_next_i:
    incq %rax
    cmpq %r12, %rax
    jl   .L_outer

.L_done:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

.size syrk, .-syrk
