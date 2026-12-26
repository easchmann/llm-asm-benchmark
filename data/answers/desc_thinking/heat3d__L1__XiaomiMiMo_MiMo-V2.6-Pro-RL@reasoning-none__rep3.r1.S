    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V): rdi=tsteps, rsi=n, rdx=A, rcx=B
    testq   %rdi, %rdi
    jz      .Ldone

    movq    %rsi, %r8           # r8 = n
    movq    %rdx, %r9           # r9 = ptrA (current source)
    movq    %rcx, %r10          # r10 = ptrB (current dest)

    # Strides in bytes
    movq    %rsi, %r11
    imulq   %rsi, %r11
    imulq   $8, %r11            # r11 = n*n*8 (i stride)
    movq    %rsi, %r12
    imulq   $8, %r12            # r12 = n*8   (j stride)

    # Build constant 0.125 in ymm14 via bit manipulation tricks
    vpxor   %xmm5, %xmm5, %xmm5         # 0
    vpcmpeqd %xmm6, %xmm6, %xmm6        # -1
    vpslld  $31, %xmm6, %xmm6           # 0x80000000
    vpsrld  $31, %xmm6, %xmm6           # 1
    vpaddd  %xmm6, %xmm5, %xmm5         # 1
    vcvtdq2pd %xmm5, %xmm5              # [1.0, 0.0]
    vmovddup %xmm5, %xmm5               # [1.0, 1.0]
    
    # Construct mask 3 << 52 = 0x0030000000000000
    vpcmpeqd %xmm7, %xmm7, %xmm7        # all ones
    vpsrlq  $62, %xmm7, %xmm7           # 3
    vpsllq  $52, %xmm7, %xmm7           # 3 << 52
    vpsubq  %xmm7, %xmm5, %xmm5         # subtract from bits of 1.0 (exp 1023->1020)
    vbroadcastsd %xmm5, %ymm14          # ymm14 = 0.125 broadcast

    movq    %rdi, %r15          # r15 = tsteps loop counter

.Lstep_loop:
    movq    $1, %rbx            # i = 1
.Li_loop:
    movq    $1, %r13            # j = 1
.Lj_loop:
    # offset_flat = i*n*n + j*n + 1 (index for k=1)
    movq    %rbx, %rax
    imulq   %rsi, %rax
    imulq   %rsi, %rax          # i*n*n
    movq    %r13, %rdx
    imulq   %rsi, %rdx          # j*n
    addq    %rdx, %rax
    addq    $1, %rax

    leaq    (%r9, %rax, 8), %rdi   # src[i, j, 1]
    leaq    (%r10, %rax, 8), %r14  # dst[i, j, 1]

    # k elements to process: n-2
    movq    %rsi, %rcx
    subq    $2, %rcx

.Lk_loop:
    cmpq    $2, %rcx
    jl      .Lk_tail

    # AVX vector loop: 2 doubles at a time
    vmovupd (%rdi), %ymm0           # mid
    vmovapd %ymm0, %ymm1            # acc = mid

    vmovupd 8(%rdi), %ymm2          # k+1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd -8(%rdi), %ymm2         # k-1
    vaddpd  %ymm2, %ymm1, %ymm1

    vmovupd (%rdi, %r12), %ymm2     # j+1
    vaddpd  %ymm2, %ymm1, %ymm1
    movq    %rdi, %rdx
    subq    %r12, %rdx
    vmovupd (%rdx), %ymm2           # j-1
    vaddpd  %ymm2, %ymm1, %ymm1

    vmovupd (%rdi, %r11), %ymm2     # i+1
    vaddpd  %ymm2, %ymm1, %ymm1
    movq    %rdi, %rdx
    subq    %r11, %rdx
    vmovupd (%rdx), %ymm2           # i-1
    vaddpd  %ymm2, %ymm1, %ymm1

    # acc is now (prod + 6*neighbors)
    # we want result = 0.125 * (prod + 2*mid) where prod is sum of 6 neighbors.
    # wait: result = 0.125*(prod) + 0.25*mid = 0.125*(prod + 2*mid)
    # Our current acc = mid + prod.
    # We need (prod + 2*mid) = (mid + prod) + mid = acc + mid
    vaddpd  %ymm0, %ymm1, %ymm1

    vmulpd  %ymm14, %ymm1, %ymm1
    vmovupd %ymm1, (%r14)

    addq    $16, %rdi
    addq    $16, %r14
    subq    $2, %rcx
    jmp     .Lk_loop

.Lk_tail:
    cmpq    $0, %rcx
    je      .Lk_done

    vmovsd  (%rdi), %xmm0           # mid
    vmovapd %xmm0, %xmm1            # acc = mid

    vmovsd  8(%rdi), %xmm2          # k+1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  -8(%rdi), %xmm2         # k-1
    vaddsd  %xmm2, %xmm1, %xmm1

    vmovsd  (%rdi, %r12), %xmm2     # j+1
    vaddsd  %xmm2, %xmm1, %xmm1
    movq    %rdi, %rdx
    subq    %r12, %rdx
    vmovsd  (%rdx), %xmm2           # j-1
    vaddsd  %xmm2, %xmm1, %xmm1

    vmovsd  (%rdi, %r11), %xmm2     # i+1
    vaddsd  %xmm2, %xmm1, %xmm1
    movq    %rdi, %rdx
    subq    %r11, %rdx
    vmovsd  (%rdx), %xmm2           # i-1
    vaddsd  %xmm2, %xmm1, %xmm1

    # acc = mid + prod. Add mid to get prod + 2*mid.
    vaddsd  %xmm0, %xmm1, %xmm1

    vmulsd  %xmm14, %xmm1, %xmm1
    vmovsd  %xmm1, (%r14)

    addq    $8, %rdi
    addq    $8, %r14
    subq    $1, %rcx
    jmp     .Lk_tail

.Lk_done:
    addq    $1, %r13                # j++
    movq    %rsi, %rax
    subq    $2, %rax                # n-2
    cmpq    %rax, %r13
    jl      .Lj_loop

    addq    $1, %rbx                # i++
    movq    %rsi, %rax
    subq    $2, %rax                # n-2
    cmpq    %rax, %rbx
    jl      .Li_loop

    # Swap source and destination
    xchg    %r9, %r10

    subq    $1, %r15
    jnz     .Lstep_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
