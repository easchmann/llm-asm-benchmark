.globl scal
scal:
    // n in %rdi, x in %rsi, a in %xmm0
    movq %rdi, %r8          // %r8 = n
    movq %rsi, %r9          // %r9 = x

    // Broadcast a to ymm0
    vbroadcastsd %xmm0, %ymm0

    // Vector loop bound
    movq %r8, %rax
    andq $-4, %rax
    xorl %ecx, %ecx         // i = 0

    testq %rax, %rax
    jz .scalar_loop

.vector_loop:
    cmpq %rax, %rcx
    jge .scalar_loop

    // compute addr = x + 8*i in rdx
    movq %r9, %rdx
    movq %rcx, %r10
    shlq $3, %r10
    addq %r10, %rdx
    vmovupd (%rdx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)

    addq $4, %rcx
    jmp .vector_loop

.scalar_loop:
    cmpq %r8, %rcx
    jge .done

    movq %r9, %rdx
    movq %rcx, %r10
    shlq $3, %r10
    addq %r10, %rdx
    movsd (%rdx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx)

    incq %rcx
    jmp .scalar_loop

.done:
    vzeroupper
    ret
