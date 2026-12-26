.text
.globl gemver
.type gemver, @function

gemver:
    push   %rbp
    mov    %rsp, %rbp
    sub    $64, %rsp

    # Save callee-saved registers
    movq   %rbx, -8(%rbp)
    movq   %r12, -16(%rbp)
    movq   %r13, -24(%rbp)
    movq   %r14, -32(%rbp)
    movq   %r15, -40(%rbp)

    # Store alpha and beta
    movsd  %xmm0, -48(%rbp)   # alpha
    movsd  %xmm1, -56(%rbp)   # beta

    # Map arguments (System V ABI: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2)
    # Stack args at rbp+16=w, rbp+24=x, rbp+32=y, rbp+40=z
    movq   %rdi, %r12         # r12 = n
    movq   %rsi, %r13         # r13 = A
    movq   24(%rbp), %r14     # r14 = x
    movq   16(%rbp), %r15     # r15 = w

    ##############################################################
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # rdx=u1, rcx=v1, r8=u2, r9=v2 (still in input registers)
    ##############################################################
    movq   $0, %r11
.Lp1_outer:
    cmpq   %r12, %r11
    jge    .Lp1_done

    # rax = &A[i*n]
    movq   %r12, %rax
    imulq  %r11, %rax
    shlq   $3, %rax
    leaq   (%r13, %rax), %rax

    # ymm0 = broadcast(u1[i]), ymm1 = broadcast(u2[i])
    vmovsd       (%rdx, %r11, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmovsd       (%r8, %r11, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Vectorized inner loop over j
    movq   %r12, %rbx
    andq   $-4, %rbx
    xorq   %r10, %r10
.Lp1_vec:
    cmpq   %rbx, %r10
    jge    .Lp1_scalar
    vmovupd  (%rcx, %r10, 8), %ymm2
    vmovupd  (%r9, %r10, 8), %ymm3
    vmovupd  (%rax, %r10, 8), %ymm5
    vmulpd   %ymm0, %ymm2, %ymm4
    vmulpd   %ymm1, %ymm3, %ymm3
    vaddpd   %ymm4, %ymm3, %ymm3
    vaddpd   %ymm5, %ymm3, %ymm3
    vmovupd  %ymm3, (%rax, %r10, 8)
    addq   $4, %r10
    jmp    .Lp1_vec
.Lp1_scalar:
    cmpq   %r12, %r10
    jge    .Lp1_inner_done
    movsd  (%rcx, %r10, 8), %xmm2
    mulsd  %xmm0, %xmm2
    movsd  (%r9, %r10, 8), %xmm3
    mulsd  %xmm1, %xmm3
    addsd  %xmm2, %xmm3
    movsd  (%rax, %r10, 8), %xmm5
    addsd  %xmm3, %xmm5
    movsd  %xmm5, (%rax, %r10, 8)
    addq   $1, %r10
    jmp    .Lp1_scalar
.Lp1_inner_done:
    addq   $1, %r11
    jmp    .Lp1_outer
.Lp1_done:

    ##############################################################
    # Phase 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    # Equivalent: for j: x += (beta * y[j]) * A[j, :]
    ##############################################################
    movq   32(%rbp), %rdx        # rdx = y
    movq   $0, %r11
.Lp2_outer:
    cmpq   %r12, %r11
    jge    .Lp2_done

    # ymm0 = broadcast(beta * y[j])
    movsd  -56(%rbp), %xmm0
    mulsd  (%rdx, %r11, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # rax = &A[j*n]
    movq   %r12, %rax
    imulq  %r11, %rax
    shlq   $3, %rax
    leaq   (%r13, %rax), %rax

    # Vectorized inner loop over i
    movq   %r12, %rbx
    andq   $-4, %rbx
    xorq   %r10, %r10
.Lp2_vec:
    cmpq   %rbx, %r10
    jge    .Lp2_scalar
    vmovupd  (%rax, %r10, 8), %ymm1
    vmovupd  (%r14, %r10, 8), %ymm5
    vmulpd   %ymm0, %ymm1, %ymm1
    vaddpd   %ymm1, %ymm5, %ymm1
    vmovupd  %ymm1, (%r14, %r10, 8)
    addq   $4, %r10
    jmp    .Lp2_vec
.Lp2_scalar:
    cmpq   %r12, %r10
    jge    .Lp2_inner_done
    movsd  (%rax, %r10, 8), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  (%r14, %r10, 8), %xmm5
    addsd  %xmm1, %xmm5
    movsd  %xmm5, (%r14, %r10, 8)
    addq   $1, %r10
    jmp    .Lp2_scalar
.Lp2_inner_done:
    addq   $1, %r11
    jmp    .Lp2_outer
.Lp2_done:

    ##############################################################
    # Phase 3: x[i] += z[i]
    ##############################################################
    movq   40(%rbp), %rdx        # rdx = z
    movq   %r12, %rbx
    andq   $-4, %rbx
    xorq   %r10, %r10
.Lp3_vec:
    cmpq   %rbx, %r10
    jge    .Lp3_scalar
    vmovupd  (%r14, %r10, 8), %ymm0
    vmovupd  (%rdx, %r10, 8), %ymm5
    vaddpd   %ymm0, %ymm5, %ymm0
    vmovupd  %ymm0, (%r14, %r10, 8)
    addq   $4, %r10
    jmp    .Lp3_vec
.Lp3_scalar:
    cmpq   %r12, %r10
    jge    .Lp3_done
    movsd  (%rdx, %r10, 8), %xmm5
    movsd  (%r14, %r10, 8), %xmm0
    addsd  %xmm5, %xmm0
    movsd  %xmm0, (%r14, %r10, 8)
    addq   $1, %r10
    jmp    .Lp3_scalar
.Lp3_done:

    ##############################################################
    # Phase 4: w[i] += alpha * dot(A[i,:], x)
    ##############################################################
    movq   $0, %r11
.Lp4_outer:
    cmpq   %r12, %r11
    jge    .Lp4_done

    # rax = &A[i*n]
    movq   %r12, %rax
    imulq  %r11, %rax
    shlq   $3, %rax
    leaq   (%r13, %rax), %rax

    # SIMD dot product of A[i,:] and x
    vpxor  %ymm0, %ymm0, %ymm0
    movq   %r12, %rbx
    andq   $-4, %rbx
    xorq   %r10, %r10
.Lp4_vec:
    cmpq   %rbx, %r10
    jge    .Lp4_scalar
    vmovupd  (%rax, %r10, 8), %ymm1
    vmovupd  (%r14, %r10, 8), %ymm2
    vmulpd   %ymm1, %ymm2, %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0
    addq   $4, %r10
    jmp    .Lp4_vec
.Lp4_scalar:
    cmpq   %r12, %r10
    jge    .Lp4_inner_done
    movsd  (%rax, %r10, 8), %xmm1
    mulsd  (%r14, %r10, 8), %xmm1
    addsd  %xmm1, %xmm0
    addq   $1, %r10
    jmp    .Lp4_scalar
.Lp4_inner_done:

    # Horizontal sum of ymm0 = [a, b, c, d]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    shufpd       $1, %xmm0, %xmm1
    addsd        %xmm1, %xmm0

    # w[i] += alpha * dot
    mulsd  -48(%rbp), %xmm0
    movsd  (%r15, %r11, 8), %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, (%r15, %r11, 8)

    addq   $1, %r11
    jmp    .Lp4_outer
.Lp4_done:

    # Epilogue
    vzeroupper
    movq   -8(%rbp), %rbx
    movq   -16(%rbp), %r12
    movq   -24(%rbp), %r13
    movq   -32(%rbp), %r14
    movq   -40(%rbp), %r15
    leave
    ret

.size gemver, .-gemver
