.text
.globl gemver
.type gemver, @function

gemver:
    # Save input arguments
    mov    %rdx, %r13       # r13 = A
    mov    %rcx, %r14       # r14 = u1
    mov    %r8,  %r15       # r15 = v1
    mov    %r9,  %rbx       # rbx = u2
    mov    %rdi, %r12       # r12 = n

    # Load stack arguments
    mov    8(%rsp),  %r10   # r10 = v2
    mov    16(%rsp), %r11   # r11 = w
    mov    24(%rsp), %rsi   # rsi = x
    mov    32(%rsp), %rdx   # rdx = y
    mov    40(%rsp), %rcx   # rcx = z

    # Stack frame
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $16, %rsp
    movsd  %xmm0, -8(%rbp)     # save alpha
    movsd  %xmm1, -16(%rbp)    # save beta

    ##############################################################
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    ##############################################################
    movq   $0, %rdi
.Lp1_outer:
    cmpq   %r12, %rdi
    jge    .Lp1_done

    # Row base pointer: &A[i*n]
    movq   %r12, %r8
    imulq  %rdi, %r8
    leaq   (,%r8,8), %r8
    leaq   (%r13, %r8), %r8

    # Broadcast u1[i] and u2[i]
    vbroadcastsd (%r14, %rdi, 8), %ymm0
    vbroadcastsd (%rbx, %rdi, 8), %ymm1

    # Vectorized inner loop
    movq   %r12, %r9
    andq   $-4, %r9
    movq   $0, %r10
.Lp1_vec:
    cmpq   %r9, %r10
    jge    .Lp1_tail_start
    vmovupd (%r15, %r10, 8), %ymm2
    vmovupd (%r10, %r10, 8), %ymm3
    vmulpd  %ymm2, %ymm0, %ymm4
    vmulpd  %ymm3, %ymm1, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm4
    vmovupd (%r8, %r10, 8), %ymm2
    vaddpd  %ymm2, %ymm4, %ymm2
    vmovupd %ymm2, (%r8, %r10, 8)
    addq   $4, %r10
    jmp    .Lp1_vec
.Lp1_tail_start:
    movq   %r9, %r10
.Lp1_tail:
    cmpq   %r12, %r10
    jge    .Lp1_inner_done
    movsd   (%r15, %r10, 8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   (%r10, %r10, 8), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    movsd   (%r8, %r10, 8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r8, %r10, 8)
    addq   $1, %r10
    jmp    .Lp1_tail
.Lp1_inner_done:
    addq   $1, %rdi
    jmp    .Lp1_outer
.Lp1_done:

    ##############################################################
    # Phase 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    #   = for each row j: x += (beta * y[j]) * A[j, :]
    ##############################################################
    movq   $0, %rdi
.Lp2_outer:
    cmpq   %r12, %rdi
    jge    .Lp2_done

    # scalar = beta * y[j]
    movsd  -16(%rbp), %xmm0
    mulsd  (%rdx, %rdi, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Row base: &A[j*n]
    movq   %r12, %r8
    imulq  %rdi, %r8
    leaq   (,%r8,8), %r8
    leaq   (%r13, %r8), %r8

    # Vectorized inner loop
    movq   %r12, %r9
    andq   $-4, %r9
    movq   $0, %r10
.Lp2_vec:
    cmpq   %r9, %r10
    jge    .Lp2_tail_start
    vmovupd (%r8, %r10, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rsi, %r10, 8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi, %r10, 8)
    addq   $4, %r10
    jmp    .Lp2_vec
.Lp2_tail_start:
    movq   %r9, %r10
.Lp2_tail:
    cmpq   %r12, %r10
    jge    .Lp2_inner_done
    mulsd  (%r8, %r10, 8), %xmm0
    movsd  (%rsi, %r10, 8), %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, (%rsi, %r10, 8)
    addq   $1, %r10
    jmp    .Lp2_tail
.Lp2_inner_done:
    addq   $1, %rdi
    jmp    .Lp2_outer
.Lp2_done:

    ##############################################################
    # Phase 3: x[i] += z[i]
    ##############################################################
    movq   %r12, %r9
    andq   $-4, %r9
    movq   $0, %rdi
.Lp3_vec:
    cmpq   %r9, %rdi
    jge    .Lp3_tail_start
    vmovupd (%rsi, %rdi, 8), %ymm0
    vmovupd (%rcx, %rdi, 8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi, %rdi, 8)
    addq   $4, %rdi
    jmp    .Lp3_vec
.Lp3_tail_start:
    movq   %r9, %rdi
.Lp3_tail:
    cmpq   %r12, %rdi
    jge    .Lp3_done
    movsd  (%rcx, %rdi, 8), %xmm0
    movsd  (%rsi, %rdi, 8), %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, (%rsi, %rdi, 8)
    addq   $1, %rdi
    jmp    .Lp3_tail
.Lp3_done:

    ##############################################################
    # Phase 4: w[i] += alpha * dot(A[row_i], x)
    ##############################################################
    movq   $0, %rdi
.Lp4_outer:
    cmpq   %r12, %rdi
    jge    .Lp4_done

    # Row base: &A[i*n]
    movq   %r12, %r8
    imulq  %rdi, %r8
    leaq   (,%r8,8), %r8
    leaq   (%r13, %r8), %r8

    # SIMD dot product
    vpxor  %ymm0, %ymm0, %ymm0
    movq   %r12, %r9
    andq   $-4, %r9
    movq   $0, %r10
.Lp4_vec:
    cmpq   %r9, %r10
    jge    .Lp4_tail_start
    vmovupd (%r8, %r10, 8), %ymm1
    vmovupd (%rsi, %r10, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq   $4, %r10
    jmp    .Lp4_vec
.Lp4_tail_start:
    movq   %r9, %r10
.Lp4_tail:
    cmpq   %r12, %r10
    jge    .Lp4_inner_done
    movsd  (%r8, %r10, 8), %xmm1
    mulsd  (%rsi, %r10, 8), %xmm1
    addsd  %xmm1, %xmm0
    addq   $1, %r10
    jmp    .Lp4_tail
.Lp4_inner_done:

    # Horizontal sum of ymm0 = [a, b, c, d]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd     %ymm1, %ymm0, %ymm0
    vextracti128 $0, %ymm0, %xmm0
    shufpd     $1, %xmm0, %xmm1
    addsd      %xmm1, %xmm0

    # w[i] += alpha * dot
    mulsd  -8(%rbp), %xmm0
    movsd  (%r11, %rdi, 8), %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, (%r11, %rdi, 8)

    addq   $1, %rdi
    jmp    .Lp4_outer
.Lp4_done:

    # Epilogue
    vzeroupper
    addq   $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.size gemver, .-gemver
