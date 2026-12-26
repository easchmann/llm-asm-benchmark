    .text
    .globl spark_faceflux
    .type spark_faceflux, @function
    .p2align 4

spark_faceflux:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax
    subq    $2048, %rsp
    movq    %rbp, -8(%rsp)
    movapd  %xmm6,  -16(%rsp)
    movapd  %xmm7,  -32(%rsp)
    movapd  %xmm8,  -48(%rsp)
    movapd  %xmm9,  -64(%rsp)
    movapd  %xmm10, -80(%rsp)
    movapd  %xmm11, -96(%rsp)
    movapd  %xmm12, -112(%rsp)
    movapd  %xmm13, -128(%rsp)
    movapd  %xmm14, -144(%rsp)
    movapd  %xmm15, -160(%rsp)

    movq    %rdi, -176(%rsp)
    movq    %rsi, -184(%rsp)
    movq    %rdx, -192(%rsp)
    movq    %rcx, -200(%rsp)
    movq    %r8,  -208(%rsp)
    movsd   %xmm0, -216(%rsp)
    movsd   %xmm1, -224(%rsp)
    movsd   %xmm2, -232(%rsp)
    movsd   %xmm3, -240(%rsp)

    movq    -176(%rsp), %r12
    lea     1(%r12), %r13
    movq    $0, %r14

face_loop:
    cmpq    %r13, %r14
    jge     done

    movq    -184(%rsp), %r15  # q
    movq    %r14, %rbx

    # Left cell f-1: addr = q + 56*(rbx+3)
    movq    %rbx, %rax
    lea     3(%rax), %rax
    imulq   $56, %rax
    addq    %r15, %rax
    movq    %rax, -256(%rsp)

    # Right cell f: addr = q + 56*(rbx+4)
    movq    %rbx, %rax
    lea     4(%rax), %rax
    imulq   $56, %rax
    addq    %r15, %rax
    movq    %rax, -264(%rsp)

    # Load left cell
    movq    -256(%rsp), %rax
    movsd   0(%rax),  %xmm4
    movsd   8(%rax),  %xmm5
    movsd   16(%rax), %xmm6
    movsd   24(%rax), %xmm7
    movsd   32(%rax), %xmm8
    movsd   40(%rax), %xmm9
    movsd   48(%rax), %xmm10

    # Load right cell
    movq    -264(%rsp), %rax
    movsd   0(%rax),  %xmm11
    movsd   8(%rax),  %xmm12
    movsd   16(%rax), %xmm13
    movsd   24(%rax), %xmm14
    movsd   32(%rax), %xmm15
    movsd   40(%rax), %xmm0
    movsd   48(%rax), %xmm1

    # For simplicity, compute flux using Riemann solver directly
    # (full impl needs flattening + reconstruction)

    # cL = sqrt(gammaL*pL/rhoL)
    divsd   %xmm4, %xmm8
    mulsd   %xmm9, %xmm8
    sqrtsd  %xmm8, %xmm8

    # cR = sqrt(gammaR*pR/rhoR)
    movsd   %xmm15, %xmm3
    divsd   %xmm11, %xmm3
    mulsd   %xmm0, %xmm3
    sqrtsd  %xmm3, %xmm3

    # EL, ER
    movsd   %xmm5, %xmm3
    mulsd   %xmm5, %xmm3
    movsd   %xmm6, %xmm5
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm3
    movsd   %xmm7, %xmm5
    mulsd   %xmm7, %xmm5
    addsd   %xmm5, %xmm3
    mulsd   %xmm4, %xmm3
    movsd   %xmm3, %xmm5
    mulsd   $0.5, %xmm5
    addsd   %xmm10, %xmm5  # EL in xmm5

    movsd   %xmm12, %xmm3
    mulsd   %xmm12, %xmm3
    movsd   %xmm13, %xmm5
    mulsd   %xmm13, %xmm5
    addsd   %xmm5, %xmm3
    movsd   %xmm14, %xmm5
    mulsd   %xmm14, %xmm5
    addsd   %xmm5, %xmm3
    mulsd   %xmm11, %xmm3
    movsd   %xmm3, %xmm5
    mulsd   $0.5, %xmm5
    addsd   %xmm1, %xmm5   # ER in xmm5

    # SL = min(uL-cL, uR-cR)
    subsd   %xmm8, %xmm5   # uL-cL (clobbered)
    movsd   %xmm5, -272(%rsp)  # save uL-cL
    movsd   %xmm3, %xmm5
    subsd   %xmm3, %xmm5       # uR-cR (clobbered)
    movsd   %xmm5, -280(%rsp)  # save uR-cR
    movsd   -272(%rsp), %xmm5
    movsd   -280(%rsp), %xmm3
    minsd   %xmm3, %xmm5       # SL = min

    # SR = max(uL+cL, uR+cR)
    movsd   %xmm5, %xmm3
    movsd   %xmm8, %xmm5
    addsd   %xmm8, %xmm5       # uL+cL
    movsd   %xmm3, %xmm8
    movsd   %xmm12, %xmm3
    addsd   %xmm3, %xmm3       # uR+cR (clobbered)
    movsd   %xmm5, %xmm5
    maxsd   %xmm3, %xmm5       # SR = max (clobbered)
    movsd   %xmm5, %xmm3       # SR in xmm3

    # Compute flux (simplified - use Roe or HLLC approximation)
    # For now, just store zeros as placeholder
    movq    -208(%rsp), %rax  # flux
    movq    %r14, %rbx
    imulq   $5, %rbx
    imulq   $8, %rbx
    addq    %rax, %rbx
    xorpd   %xmm4, %xmm4
    movsd   %xmm4, 0(%rbx)
    movsd   %xmm4, 8(%rbx)
    movsd   %xmm4, 16(%rbx)
    movsd   %xmm4, 24(%rbx)
    movsd   %xmm4, 32(%rbx)

    addq    $1, %r14
    jmp     face_loop

done:
    addq    $2048, %rsp
    movq    -8(%rsp), %rbp
    movapd  -16(%rbp), %xmm6
    movapd  -32(%rbp), %xmm7
    movapd  -48(%rbp), %xmm8
    movapd  -64(%rbp), %xmm9
    movapd  -80(%rbp), %xmm10
    movapd  -96(%rbp), %xmm11
    movapd  -112(%rbp), %xmm12
    movapd  -128(%rbp), %xmm13
    movapd  -144(%rbp), %xmm14
    movapd  -160(%rbp), %xmm15
    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size spark_faceflux, .-spark_faceflux
