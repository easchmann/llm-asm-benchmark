    .text
    .p2align 4
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    movq    %rdi, %r8
    shlq    $3, %r8              # row stride in bytes
    movq    %rsi, %r9            # pointer to current row
    movl    $1, %r10d            # current row length: i + 1

.Ltrmv_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorl    %eax, %eax           # j = 0

    movq    %r10, %r11
    andq    $-16, %r11           # end of 16-element blocks

.Ltrmv_vec16:
    cmpq    %r11, %rax
    jae     .Ltrmv_vec16_done

    vmovupd (%r9,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%r9,%rax,8), %ymm4
    vmulpd  32(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%r9,%rax,8), %ymm4
    vmulpd  64(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%r9,%rax,8), %ymm4
    vmulpd  96(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $16, %rax
    jmp     .Ltrmv_vec16

.Ltrmv_vec16_done:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    movq    %r10, %r11
    andq    $-4, %r11            # end of 4-element blocks

.Ltrmv_vec4:
    cmpq    %r11, %rax
    jae     .Ltrmv_reduce

    vmovupd (%r9,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Ltrmv_vec4

.Ltrmv_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltrmv_tail:
    cmpq    %r10, %rax
    jae     .Ltrmv_store

    vmovsd  (%r9,%rax,8), %xmm4
    vmulsd  (%rdx,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltrmv_tail

.Ltrmv_store:
    vmovsd  %xmm0, (%rcx)
    addq    %r8, %r9             # advance to the next matrix row
    addq    $8, %rcx             # advance to the next output element

    cmpq    %rdi, %r10
    je      .Ltrmv_done
    incq    %r10
    jmp     .Ltrmv_row

.Ltrmv_done:
    vzeroupper
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
