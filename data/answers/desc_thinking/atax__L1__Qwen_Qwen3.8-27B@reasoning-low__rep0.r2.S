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

    # Compute row stride in bytes: rbx = n * 8
    movq    %r11, %rbx
    salq    $3, %rbx

    # ============================================================
    # Step 1: Zero y (n doubles)
    # ============================================================
    movq    %r14, %rax        # rax = write pointer
    movq    %r11, %rcx
    shrq    $3, %rcx          # rcx = n/8
    jz      .s1t
    movq    %rcx, %rdx
    salq    $6, %rdx          # rdx = rcx * 64
    leaq    (%rax,%rdx), %rdx # rdx = rax + rdx = end pointer
    vxorps  %ymm0, %ymm0, %ymm0
.s1l:
    vmovups %ymm0, (%rax)
    vmovups %ymm0, 32(%rax)
    addq    $64, %rax
    cmpq    %rax, %rdx
    jne     .s1l
.s1t:
    movq    %r11, %rcx
    andq    $7, %rcx          # rcx = n%8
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
    movq    %r10, %rdi        # rdi = i
    jz      .s3

.s2o:
    # Compute row pointer: &A[i*n]
    movq    %rdi, %rax
    imulq   %rbx, %rax
    leaq    (%r12,%rax), %rsi  # rsi = &A[i*n]

    # Initialize accumulator
    vxorps  %ymm0, %ymm0, %ymm0

    # Main inner loop: process 8 doubles at a time
    movq    %r11, %rcx
    shrq    $3, %rcx          # rcx = n/8
    jz      .s2t
    movq    %r13, %rdx        # rdx = &x[0]

.s2i:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $64, %rsi
    addq    $64, %rdx
    decq    %rcx
    jnz     .s2i

    # Tail: handle remaining n%8 elements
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

    # Reduce ymm0 (8 lanes) to scalar
.s2r:
    vextractf128 $0, %ymm0, %xmm1
    vextractf128 $1, %ymm0, %xmm2
    vaddpd     %xmm2, %xmm1, %xmm1
    movhlps    %xmm1, %xmm2
    vaddpd     %xmm2, %xmm1, %xmm1
    vaddsd     %xmm1, %xmm1, %xmm1

    # Store result to tmp[i]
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
    movq    %r10, %rdi        # rdi = i
    jz      .done

.s3o:
    # rax = i*8 (offset into tmp)
    movq    %rdi, %rax
    salq    $3, %rax

    # Broadcast tmp[i] to all 8 YMM lanes
    vbroadcastsd (%r15,%rax), %ymm0
    vextractf128 $0, %ymm0, %xmm3

    # Row pointer: &A[i*n]
    movq    %rdi, %rcx
    imulq   %rbx, %rcx
    leaq    (%r12,%rcx), %rsi

    # y pointer
    movq    %r14, %rdx        # rdx = &y[0]

    # Main inner loop: 8 doubles at a time
    movq    %r11, %r8
    shrq    $3, %r8           # r8 = n/8
    jz      .s3t

.s3i:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    addq    $64, %rsi
    addq    $64, %rdx
    decq    %r8
    jnz     .s3i

    # Tail: handle remaining n%8 elements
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
