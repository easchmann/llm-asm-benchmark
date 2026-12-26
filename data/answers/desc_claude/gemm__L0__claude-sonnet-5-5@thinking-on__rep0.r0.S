    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq %rbx
    pushq %r12
    leaq (,%rsi,8), %r10          # row stride of C and B in bytes
    vbroadcastsd %xmm1, %ymm1     # beta (low lane still holds beta for scalar use)
.Lrow:
    # scale C row by beta
    xorq %rax, %rax
.Lsv:
    leaq 4(%rax), %r11
    cmpq %rsi, %r11
    ja .Lst
    vmulpd (%rcx,%rax,8), %ymm1, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    movq %r11, %rax
    jmp .Lsv
.Lst:
    cmpq %rsi, %rax
    jae .Lsd
    vmovsd (%rcx,%rax,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%rax,8)
    incq %rax
    jmp .Lst
.Lsd:
    xorq %rbx, %rbx               # k
    movq %r9, %r12                # pointer to B row k
.Lk:
    cmpq %rdx, %rbx
    jae .Lkd
    vmovsd (%r8,%rbx,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2    # alpha*A[i,k]
    vbroadcastsd %xmm2, %ymm2
    xorq %rax, %rax
.Lv:
    leaq 4(%rax), %r11
    cmpq %rsi, %r11
    ja .Lt
    vmulpd (%r12,%rax,8), %ymm2, %ymm3
    vaddpd (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    movq %r11, %rax
    jmp .Lv
.Lt:
    cmpq %rsi, %rax
    jae .Ljd
    vmulsd (%r12,%rax,8), %xmm2, %xmm3
    vaddsd (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%rax,8)
    incq %rax
    jmp .Lt
.Ljd:
    addq %r10, %r12
    incq %rbx
    jmp .Lk
.Lkd:
    addq %r10, %rcx
    leaq (%r8,%rdx,8), %r8
    decq %rdi
    jnz .Lrow
    vzeroupper
    popq %r12
    popq %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
