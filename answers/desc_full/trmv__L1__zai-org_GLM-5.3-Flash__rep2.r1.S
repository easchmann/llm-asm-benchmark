    .text
    .p2align 4
    .globl trmv
    .type trmv, @function
trmv:
    push    %rbx                    # rbx is callee-saved; we use it for row base
    xor     %r8d, %r8d              # i = 0 (row index)

.Lrow_loop:
    cmp     %rdi, %r8
    jge     .Ldone

    # rax = byte offset of row i, rbx -> start of row i
    mov     %r8, %rax
    imul    %rdi, %rax
    shl     $3, %rax
    lea     (%rsi,%rax), %rbx

    lea     1(%r8), %r9             # r9 = i + 1 = number of valid elements
    mov     %r9, %r10
    and     $-4, %r10               # r10 = number of elements in full 4-blocks

    vxorpd  %ymm0, %ymm0, %ymm0     # acc0
    vxorpd  %ymm1, %ymm1, %ymm1     # acc1
    xor     %r11d, %r11d            # j = 0 (elements consumed)
    mov     %r10, %rax              # rax = remaining full-block elements

.Lvec8:
    cmp     $8, %rax
    jb      .Lvec4

    vmovupd (%rbx,%r11,8), %ymm2
    vmovupd 32(%rbx,%r11,8), %ymm3
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
    vmulpd  32(%rdx,%r11,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $8, %r11
    sub     $8, %rax
    jmp     .Lvec8

.Lvec4:
    test    %rax, %rax
    jz      .Lscalar

    vmovupd (%rbx,%r11,8), %ymm2
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %r11                # advance past the 4 elements just used

.Lscalar:
    vxorpd  %xmm3, %xmm3, %xmm3     # scalar accumulator for the 0..3 tail
    cmp     %r9, %r11
    jae     .Lcombine

.Lscalar_loop:
    vmovsd  (%rbx,%r11,8), %xmm2
    vmulsd  (%rdx,%r11,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    inc     %r11
    cmp     %r9, %r11
    jb      .Lscalar_loop

.Lcombine:
    # y[i] = sum of all lanes of acc0/acc1 + scalar tail
    vaddpd          %ymm1, %ymm0, %ymm0
    vextractf128    $1, %ymm0, %xmm1    # xmm1 = [a2, a3]
    vaddpd          %xmm1, %xmm0, %xmm0 # xmm0 = [a0+a2, a1+a3]
    vhaddpd         %xmm0, %xmm0, %xmm0 # lane0 = total
    vaddsd          %xmm3, %xmm0, %xmm0
    vmovsd          %xmm0, (%rcx,%r8,8)

    inc     %r8
    cmp     %rdi, %r8
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %rbx
    ret

    .size trmv, .-trmv
