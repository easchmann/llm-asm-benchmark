    .text
    .globl atax

atax:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save parameters to callee-saved registers
    movq    %rdi, %r10        # r10 = m
    movq    %rsi, %r11        # r11 = n
    movq    %rdx, %r12        # r12 = A
    movq    %rcx, %r13        # r13 = x
    movq    %r8,  %r14        # r14 = y
    movq    %r9,  %r15        # r15 = tmp

    # Row stride in bytes
    movq    %r11, %rbx
    salq    $3, %rbx

    # ============================================================
    # Step 1: Zero y (n doubles)
    # ============================================================
    movq    %r14, %rax
    movq    %r11, %rcx
    shrq    $3, %rcx
    jz      .s1t
    movq    %rcx, %rdx
    salq    $6, %rdx
    leaq    (%rax,%rdx), %rdx
    vxorps  %ymm0, %ymm0, %ymm0
.s1l:
    vmovups %ymm0, (%rax)
    vmovups %ymm0, 32(%rax)
    addq    $64, %rax
    cmpq    %rax, %rdx
    jne     .s1l
.s1t:
    movq    %r11, %rcx
    andq    $7, %rcx
    jz      .s2
    vxorps  %xmm0, %xmm0, %xmm0
.s1tl:
    movsd   %xmm0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .s1tl

    # ============================================================
    # Step 2: tmp[i] = dot(A[i], x) for i = 0..m-1
    # ============================================================
.s2:
    movq    %r10, %rdi
    jz      .s3

.s2o:
    # Row pointer: &A[i*n]
    movq    %rdi, %rax
    imulq   %rbx, %rax
    leaq    (%r12,%rax), %rsi

    # Initialize accumulator
    vxorps  %ymm0, %ymm0, %ymm0

    # Main loop: 8 doubles per iteration
    movq    %r11, %rcx
    shrq    $3, %rcx
    jz      .s2t
    movq    %r13, %rdx

.s2i:
    vmovupd (%rsi), %ymm1
    vmovupd 32(%rsi), %ymm4
    vmovupd (%rdx), %ymm2
    vmovupd 32(%rdx), %ymm5
    vmulpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $64, %rsi
    addq    $64, %rdx
    decq    %rcx
    jnz     .s2i

    # Tail: remaining n%8 elements
.s2t:
    movq    %r11, %rcx
    andq    $7, %rcx
    jz      .s2r
.s2tl:
    movsd   (%rsi), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .s2tl

    # Reduce ymm0 (4 doubles) to scalar
.s2r:
    vextractf128 $0, %ymm0, %xmm1
    vextractf128 $1, %ymm0, %xmm2
    vaddpd     %xmm2, %xmm1, %xmm1
    movhlps    %xmm1, %xmm2
    addsd      %xmm2, %xmm1

    # Store to tmp[i]
    movq    %rdi, %rax
    salq    $3, %rax
    movsd   %xmm1, (%r15,%rax)

    incq    %rdi
    cmpq    %r10, %rdi
    jl      .s2o

    # ============================================================
    # Step 3: y[j] += A[i][j] * tmp[i] for all i, j
    # ============================================================
.s3:
    movq    %r10, %rdi
    jz      .done

.s3o:
    # Broadcast tmp[i]
    movq    %rdi, %rax
    salq    $3, %rax
    vbroadcastsd (%r15,%rax), %ymm0
    vextractf128 $0, %ymm0, %xmm3

    # Row pointer
    movq    %rdi, %rcx
    imulq   %rbx, %rcx
    leaq    (%r12,%rcx), %rsi

    # y pointer
    movq    %r14, %rdx

    # Main loop: 8 doubles per iteration
    movq    %r11, %r8
    shrq    $3, %r8
    jz      .s3t

.s3i:
    vmovupd (%rsi), %ymm1
    vmovupd 32(%rsi), %ymm4
    vmovupd (%rdx), %ymm2
    vmovupd 32(%rdx), %ymm5
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm4, %ymm4
    vaddpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm2, (%rdx)
    vmovupd %ymm5, 32(%rdx)
    addq    $64, %rsi
    addq    $64, %rdx
    decq    %r8
    jnz     .s3i

    # Tail: remaining n%8 elements
.s3t:
    movq    %r11, %r8
    andq    $7, %r8
    jz      .s3n
.s3tl:
    movsd   (%rsi), %xmm1
    mulsd   %xmm3, %xmm1
    movsd   (%rdx), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .s3tl

.s3n:
    incq    %rdi
    cmpq    %r10, %rdi
    jl      .s3o

    # ============================================================
    # Epilogue
    # ============================================================
.done:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
