    .text
    .globl dot
    .type dot, @function

dot:
    # System V AMD64 ABI:
    #   rdi = n
    #   rsi = x
    #   rdx = y
    # returns xmm0

    vxorpd %ymm0, %ymm0, %ymm0      # total accumulator (as YMM, but only xmm0 used later)
    vxorpd %ymm1, %ymm1, %ymm1      # accumulator for 8-blocks
    vxorpd %ymm2, %ymm2, %ymm2      # second accumulator for ILP

    mov %rdi, %rax
    shr $3, %rax                    # number of 8-element blocks
    test %rax, %rax
    jz  .L4_loop

    # process 8 at a time
    mov %rsi, %r8
    mov %rdx, %r9
.L8_loop:
    vmovupd (%r8), %ymm3
    vmovupd (%r9), %ymm4
    vmulpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1

    vmovupd 32(%r8), %ymm3
    vmovupd 32(%r9), %ymm4
    vmulpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2

    add $64, %r8
    add $64, %r9
    dec %rax
    jnz .L8_loop

    # combine the two accumulators
    vaddpd %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1

    # add to total
    vaddpd %xmm1, %xmm0, %xmm0
    vzeroupper

    # prepare remainder = n % 8
    mov %rdi, %rax
    and $7, %rax
    test %rax, %rax
    jz  .done

    # update pointers to end of 8-block section
    lea (,%rax,8), %rcx
    mov %r8, %rsi
    mov %r9, %rdx
    mov %rax, %rdi
    jmp .scalar_loop

.L4_loop:
    vxorpd %ymm3, %ymm3, %ymm3
    mov %rdi, %rax
    shr $2, %rax
    test %rax, %rax
    jz .L_scalar_entry

    mov %rsi, %r8
    mov %rdx, %r9
.L4:
    vmovupd (%r8), %ymm4
    vmovupd (%r9), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    add $32, %r8
    add $32, %r9
    dec %rax
    jnz .L4

    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vaddpd %xmm3, %xmm0, %xmm0
    vzeroupper

    # remainder after 4-blocks
    mov %rdi, %rax
    and $3, %rax
    test %rax, %rax
    jz .done

    mov %r8, %rsi
    mov %r9, %rdx
    mov %rax, %rdi
    jmp .scalar_loop

.L_scalar_entry:
    # no 4-blocks possible
    mov %rdi, %rax

.scalar_loop:
    # scalar loop for remainder (rax elements)
    mov %rax, %rcx
    xorps %xmm1, %xmm1
.L_scalar:
    movsd (%rsi), %xmm2
    mulsd (%rdx), %xmm2
    addsd %xmm2, %xmm1
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .L_scalar

    vaddsd %xmm1, %xmm0, %xmm0

.done:
    ret

    .size dot, .-dot
