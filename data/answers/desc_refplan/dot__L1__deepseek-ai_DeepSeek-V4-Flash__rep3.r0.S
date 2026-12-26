    .text
    .globl dot
dot:
    # rdi = n, rsi = x, rdx = y
    # return value in xmm0

    xor     %eax, %eax
    vpxor   %ymm0, %ymm0, %ymm0

    # rax = n & -4  (number of elements in vector part)
    mov     %rdi, %rax
    and     $-4, %rax

    # Vector loop counter i in rcx
    xor     %ecx, %ecx
    test    %rax, %rax
    jz      .L_scalar_loop

.L_vector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    add     $4, %rcx
    cmp     %rax, %rcx
    jl      .L_vector_loop

    # Reduce 4 lanes to 1
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0

.L_scalar_loop:
    cmp     %rdi, %rcx
    jge     .L_done

    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    inc     %rcx
    jmp     .L_scalar_loop

.L_done:
    vzeroupper
    ret
