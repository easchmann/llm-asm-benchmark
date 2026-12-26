    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    pushq %r12

    movq %rdi, %r11
    shlq $3, %r11              # row size in bytes = n * 8

    movq %rdi, %r12
    andq $-4, %r12
    shlq $3, %r12              # bytes covered by full 4-double vectors

    movq %rdi, %rax            # row counter

.Lrow_loop:
    xorl %r10d, %r10d          # byte offset within row and x
    vxorpd %ymm4, %ymm4, %ymm4 # A row dot accumulator
    vxorpd %ymm5, %ymm5, %ymm5 # B row dot accumulator

.Lvec_loop:
    cmpq %r12, %r10
    jae .Lreduce

    vmovupd (%r8,%r10,1), %ymm2    # x[j:j+4]
    vmovupd (%rsi,%r10,1), %ymm3   # A[i][j:j+4]
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm4, %ymm4

    vmovupd (%rdx,%r10,1), %ymm6   # B[i][j:j+4]
    vmulpd %ymm2, %ymm6, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5

    addq $32, %r10
    jmp .Lvec_loop

.Lreduce:
    vextractf128 $1, %ymm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4
    vpermilpd $1, %xmm4, %xmm6
    vaddsd %xmm6, %xmm4, %xmm2     # xmm2 = dot(A[i], x)

    vextractf128 $1, %ymm5, %xmm7
    vaddpd %xmm7, %xmm5, %xmm5
    vpermilpd $1, %xmm5, %xmm7
    vaddsd %xmm7, %xmm5, %xmm3     # xmm3 = dot(B[i], x)

.Ltail_loop:
    cmpq %r11, %r10
    jae .Lfinish_row

    vmovsd (%r8,%r10,1), %xmm4
    vmovsd (%rsi,%r10,1), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2

    vmovsd (%rdx,%r10,1), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3

    addq $8, %r10
    jmp .Ltail_loop

.Lfinish_row:
    vmovsd %xmm2, (%rcx)           # tmp[i] = dot(A[i], x)
    vmulsd %xmm2, %xmm0, %xmm4    # alpha * tmp[i]
    vmulsd %xmm3, %xmm1, %xmm5    # beta * dot(B[i], x)
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r9)

    addq %r11, %rsi
    addq %r11, %rdx
    addq $8, %rcx
    addq $8, %r9

    subq $1, %rax
    jne .Lrow_loop

    vzeroupper
    popq %r12
    ret
    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
