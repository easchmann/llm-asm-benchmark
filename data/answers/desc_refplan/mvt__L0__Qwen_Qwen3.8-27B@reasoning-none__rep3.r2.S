    .text
    .globl mvt

mvt:
    # rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A

    movq    %r9,  %r12          # A base
    movq    %rsi, %r13          # x1 base
    movq    %rdx, %r14          # x2 base
    movq    %rcx, %r15          # y_1 base
    movq    %r8,  %r16          # y_2 base
    movq    %rdi, %r17          # n

    # vec_limit = n & ~3
    movq    %r17, %rax
    andq    $-4, %rax           # rax = vec_limit

    xorl    %r10d, %r10d        # i = 0

    .Louter:
    cmpq    %r17, %r10
    jge     .Lfinish

    # A row base = &A[i*n]
    movq    %r10, %rbx
    imulq   %r17, %rbx          # rbx = i*n
    salq    $3, %rbx            # rbx = i*n*8
    addq    %r12, %rbx          # rbx = &A[i*n]

    vxorpd  %ymm2, %ymm2, %ymm2  # dot product accumulator

    # Broadcast y_2[i]
    vmovsd      (%r16, %r10, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    xorl    %r11d, %r11d        # j = 0

    cmpq    $4, %r17
    jl      .Lscalar_tail

    .Lvec_inner:
    cmpq    %rax, %r11
    jge     .Lscalar_tail

    vmovupd (%rbx, %r11, 8), %ymm0    # A segment
    vmovupd (%r15, %r11, 8), %ymm1    # y_1 segment

    vmulpd  %ymm1, %ymm0, %ymm4       # A * y_1
    vaddpd  %ymm4, %ymm2, %ymm2

    vmulpd  %ymm3, %ymm0, %ymm5       # A * y_2[i]
    vmovupd (%r14, %r11, 8), %ymm6    # x2 segment
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r14, %r11, 8)

    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Lvec_inner

    .Lscalar_tail:
    cmpq    %r17, %r11
    jge     .Lreduce

    .Lscalar_inner:
    vmovsd      (%rbx, %r11, 8), %xmm0
    vmovsd      (%r15, %r11, 8), %xmm1
    vmulpd      %xmm1, %xmm0, %xmm0   # A[i][j] * y_1[j]

    # Add to ymm2 lane 0
    vextractf128 $0, %ymm2, %xmm2
    addsd       %xmm0, %xmm2
    vinsertf128 $0, %xmm2, %ymm2, %ymm2

    # x2[j] += A[i][j] * y_2[i]
    vextractf128 $0, %ymm3, %xmm3
    vmovsd      (%rbx, %r11, 8), %xmm4
    vmulpd      %xmm3, %xmm4, %xmm4
    vmovsd      (%r14, %r11, 8), %xmm5
    addsd       %xmm4, %xmm5
    vmovsd      %xmm5, (%r14, %r11, 8)

    addq    $1, %r11
    cmpq    %r17, %r11
    jl      .Lscalar_inner

    .Lreduce:
    vextractf128 $1, %ymm2, %xmm0
    vextractf128 $0, %ymm2, %xmm1
    vaddpd     %xmm1, %xmm0, %xmm0
    movapd     %xmm0, %xmm1
    vshufpd    $0x1, %xmm1, %xmm1, %xmm1
    vaddpd     %xmm0, %xmm1, %xmm1
    vmovsd     %xmm1, %xmm2

    vmovsd      (%r13, %r10, 8), %xmm3
    addsd       %xmm2, %xmm3
    vmovsd      %xmm3, (%r13, %r10, 8)

    addq    $1, %r10
    jmp     .Louter

    .Lfinish:
    vzeroupper
    ret
