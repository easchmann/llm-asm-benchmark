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

    # Save alpha and beta
    movsd  %xmm0, -48(%rbp)   # alpha
    movsd  %xmm1, -56(%rbp)   # beta

    # Argument setup:
    #   rdi=n rsi=A rdx=u1 rcx=v1 r8=u2 r9=v2
    #   [rbp+16]=w [rbp+24]=x [rbp+32]=y [rbp+40]=z
    movq   %rdi, %r12         # n
    movq   %rsi, %r13         # A

    ##############################################################
    # Phase 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    #   rdx=u1  rcx=v1  r8=u2  r9=v2
    #   rax=i  r10=&A[i*n]  r11=n&~3  rbx=j
    ##############################################################
    xorq   %rax, %rax
.Lp1_outer:
    cmpq   %r12, %rax
    jge    .Lp1_done

    movq   %r12, %r10
    imulq  %rax, %r10
    leaq   (%r13, %r10, 8), %r10      # r10 = &A[i*n]

    vmovsd       (%rdx, %rax, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0         # ymm0 = u1[i]
    vmovsd       (%r8, %rax, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1         # ymm1 = u2[i]

    movq   %r12, %r11
    andq   $-4, %r11
    xorq   %rbx, %rbx
.Lp1_vec:
    cmpq   %r11, %rbx
    jge    .Lp1_scalar
    vmovupd  (%rcx, %rbx, 8), %ymm2
    vmovupd  (%r9,  %rbx, 8), %ymm3
    vmovupd  (%r10, %rbx, 8), %ymm4
    vmulpd   %ymm0, %ymm2, %ymm5
    vmulpd   %ymm1, %ymm3, %ymm3
    vaddpd   %ymm5, %ymm3, %ymm3
    vaddpd   %ymm4, %ymm3, %ymm3
    vmovupd  %ymm3, (%r10, %rbx, 8)
    addq   $4, %rbx
    jmp    .Lp1_vec
.Lp1_scalar:
    cmpq   %r12, %rbx
    jge    .Lp1_next
    movsd  (%rcx, %rbx, 8), %xmm2
    mulsd  %xmm0, %xmm2
    movsd  (%r9,  %rbx, 8), %xmm3
    mulsd  %xmm1, %xmm3
    addsd  %xmm2, %xmm3
    movsd  (%r10, %rbx, 8), %xmm4
    addsd  %xmm3, %xmm4
    movsd  %xmm4, (%r10, %rbx, 8)
    addq   $1, %rbx
    jmp    .Lp1_scalar
.Lp1_next:
    addq   $1, %rax
    jmp    .Lp1_outer
.Lp1_done:

    ##############################################################
    # Phase 2: x[i] += beta * A[j*n+i] * y[j]  (for all j)
    #   r11=y  r14=x  r10=&A[j*n]
    #   rax=j  rbx=n&~3  rdi=i
    ##############################################################
    movq   32(%rbp), %r11     # r11 = y
    movq   24(%rbp), %r14     # r14 = x
    xorq   %rax, %rax
.Lp2_outer:
    cmpq   %r12, %rax
    jge    .Lp2_done

    movsd  -56(%rbp), %xmm0
    mulsd  (%r11, %rax, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = beta * y[j]

    movq   %r12, %r10
    imulq  %rax, %r10
    leaq   (%r13, %r10, 8), %r10   # r10 = &A[j*n]

    movq   %r12, %rbx
    andq   $-4, %rbx
    xorq   %rdi, %rdi
.Lp2_vec:
    cmpq   %rbx, %rdi
    jge    .Lp2_scalar
    vmovupd  (%r10, %rdi, 8), %ymm1
    vmovupd  (%r14, %rdi, 8), %ymm2
    vmulpd   %ymm0, %ymm1, %ymm1
    vaddpd   %ymm1, %ymm2, %ymm2
    vmovupd  %ymm2, (%r14, %rdi, 8)
    addq   $4, %rdi
    jmp    .Lp2_vec
.Lp2_scalar:
    cmpq   %r12, %rdi
    jge    .Lp2_next
    movsd  (%r10, %rdi, 8), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  (%r14, %rdi, 8), %xmm2
    addsd  %xmm1, %xmm2
    movsd  %xmm2, (%r14, %rdi, 8)
    addq   $1, %rdi
    jmp    .Lp2_scalar
.Lp2_next:
    addq   $1, %rax
    jmp    .Lp2_outer
.Lp2_done:

    ##############################################################
    # Phase 3: x[i] += z[i]
    #   r11=z  r14=x  rbx=n&~3  rdi=i
    ##############################################################
    movq   40(%rbp), %r11     # r11 = z
    movq   %r12, %rbx
    andq   $-4, %rbx
    xorq   %rdi, %rdi
.Lp3_vec:
    cmpq   %rbx, %rdi
    jge    .Lp3_scalar
    vmovupd  (%r14, %rdi, 8), %ymm0
    vmovupd  (%r11, %rdi, 8), %ymm1
    vaddpd   %ymm0, %ymm1, %ymm1
    vmovupd  %ymm1, (%r14, %rdi, 8)
    addq   $4, %rdi
    jmp    .Lp3_vec
.Lp3_scalar:
    cmpq   %r12, %rdi
    jge    .Lp3_done
    movsd  (%r14, %rdi, 8), %xmm0
    addsd  (%r11, %rdi, 8), %xmm0
    movsd  %xmm0, (%r14, %rdi, 8)
    addq   $1, %rdi
    jmp    .Lp3_scalar
.Lp3_done:

    ##############################################################
    # Phase 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    #   r15=w  r14=x  r10=&A[i*n]
    #   rax=i  rbx=n&~3  rdi=j
    ##############################################################
    movq   16(%rbp), %r15     # r15 = w
    xorq   %rax, %rax
.Lp4_outer:
    cmpq   %r12, %rax
    jge    .Lp4_done

    movq   %r12, %r10
    imulq  %rax, %r10
    leaq   (%r13, %r10, 8), %r10   # r10 = &A[i*n]

    # Dot product of A[i*n..i*n+n-1] and x[0..n-1]
    vpxor  %ymm0, %ymm0, %ymm0
    movq   %r12, %rbx
    andq   $-4, %rbx
    xorq   %rdi, %rdi
.Lp4_vec:
    cmpq   %rbx, %rdi
    jge    .Lp4_scalar
    vmovupd  (%r10, %rdi, 8), %ymm1
    vmovupd  (%r14, %rdi, 8), %ymm2
    vmulpd   %ymm1, %ymm2, %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0
    addq   $4, %rdi
    jmp    .Lp4_vec
.Lp4_scalar:
    cmpq   %r12, %rdi
    jge    .Lp4_dot_done
    movsd  (%r10, %rdi, 8), %xmm1
    mulsd  (%r14, %rdi, 8), %xmm1
    addsd  %xmm1, %xmm0
    addq   $1, %rdi
    jmp    .Lp4_scalar
.Lp4_dot_done:

    # Horizontal sum: ymm0 = [a,b,c,d] -> a+b+c+d in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    haddpd       %xmm0, %xmm0       # xmm0[0] = a+b+c+d

    # w[i] += alpha * dot
    mulsd  -48(%rbp), %xmm0
    movsd  (%r15, %rax, 8), %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, (%r15, %rax, 8)

    addq   $1, %rax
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
