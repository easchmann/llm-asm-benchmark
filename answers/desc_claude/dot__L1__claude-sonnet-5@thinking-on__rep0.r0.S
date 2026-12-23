    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    xor     %rax, %rax
    vxorpd  %ymm0, %ymm0, %ymm0

    mov     %rdi, %rcx
    and     $-4, %rcx          # rcx = n rounded down to multiple of 4

.vec_loop:
    cmp     %rcx, %rax
    jge     .vec_done

    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0

    add     $4, %rax
    jmp     .vec_loop

.vec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vzeroupper

.scalar_loop:
    cmp     %rdi, %rax
    jge     .scalar_done

    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    inc     %rax
    jmp     .scalar_loop

.scalar_done:
    ret

    .size dot, .-dot
