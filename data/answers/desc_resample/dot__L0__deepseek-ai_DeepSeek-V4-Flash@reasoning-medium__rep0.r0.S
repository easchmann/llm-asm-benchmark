    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    mov rax, rdi            # rax = n
    mov r11, rax            # copy n
    shr r11, 2              # r11 = n / 4
    and rax, 3              # rax = n % 4
    test r11, r11
    jz .L_tail_only

    # main vector loop (processes 4 doubles per iteration)
    vxorpd ymm0, ymm0, ymm0   # vector accumulator
    xor r8, r8                # i = 0
    mov rcx, r11              # loop counter = n / 4

.L_vec_loop:
    vmovupd (%rsi,%r8,8), %ymm1
    vmovupd (%rdx,%r8,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %r8
    dec %rcx
    jnz .L_vec_loop

    # horizontal sum of ymm0 -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # handle remaining 0-3 elements
    test %rax, %rax
    jz .L_done

    lea (%rsi,%r8,8), %r9    # pointer to x[i]
    lea (%rdx,%r8,8), %r10   # pointer to y[i]
    mov %rax, %rcx           # tail counter
.L_tail_loop:
    movsd (%r9), %xmm2
    mulsd (%r10), %xmm2
    addsd %xmm2, %xmm0
    add $8, %r9
    add $8, %r10
    dec %rcx
    jnz .L_tail_loop

    ret

.L_tail_only:
    # n < 4, use simple scalar loop
    vxorpd %xmm0, %xmm0, %xmm0
    xor %r8, %r8
    mov %rdi, %rcx
.L_scalar_loop:
    movsd (%rsi,%r8,8), %xmm1
    mulsd (%rdx,%r8,8), %xmm1
    addsd %xmm1, %xmm0
    inc %r8
    dec %rcx
    jnz .L_scalar_loop

.L_done:
    ret
    .size dot, .-dot
