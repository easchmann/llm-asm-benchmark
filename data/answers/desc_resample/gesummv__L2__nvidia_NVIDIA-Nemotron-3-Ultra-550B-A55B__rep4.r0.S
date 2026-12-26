.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    pushq %rbx
    pushq %rbp
    pushq %r12
    .cfi_offset %rbx, -16
    .cfi_offset %rbp, -24
    .cfi_offset %r12, -32

    movq %rdx, %rbx        # save B
    movq %r9, %rbp         # save y
    movq %rcx, %r12        # save tmp

    vmovsd %xmm0, %xmm5    # save alpha
    vmovsd %xmm1, %xmm6    # save beta

    leaq (,%rdi,8), %rdx   # stride = n * 8

    movq %rdi, %r11
    shrq $2, %r11          # vec_count = n / 4

    # First loop: tmp = A * x
    movq %rsi, %r9         # row_ptr_A = A
    xorq %rax, %rax        # i = 0
.Louter_A:
    vxorpd %ymm2, %ymm2, %ymm2   # accumulator = 0
    xorq %r10, %r10              # j = 0

    movq %r11, %rcx              # vector loop counter
    testq %rcx, %rcx
    jz .Lscalar_A

.Lvec_loop_A:
    vmovupd (%r9,%r10,8), %ymm0      # load 4 elements from A row
    vmovupd (%r8,%r10,8), %ymm1      # load 4 elements from x
    vmulpd %ymm1, %ymm0, %ymm0       # multiply
    vaddpd %ymm0, %ymm2, %ymm2       # accumulate
    addq $4, %r10
    decq %rcx
    jnz .Lvec_loop_A

.Lscalar_A:
    movq %rdi, %rcx
    subq %r10, %rcx          # remaining elements
    jz .Lstore_tmp_A

    vxorpd %xmm3, %xmm3, %xmm3   # scalar accumulator
.Lscalar_loop_A:
    vmovsd (%r9,%r10,8), %xmm0
    vmovsd (%r8,%r10,8), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm3, %xmm3
    incq %r10
    decq %rcx
    jnz .Lscalar_loop_A

.Lstore_tmp_A:
    # horizontal sum of ymm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r12,%rax,8)   # tmp[i] = sum

    addq %rdx, %r9          # row_ptr_A += stride
    incq %rax
    cmpq %rdi, %rax
    jl .Louter_A

    # Second loop: y = alpha * tmp + beta * B * x
    movq %rbx, %r9         # row_ptr_B = B
    xorq %rax, %rax        # i = 0
.Louter_B:
    vxorpd %ymm2, %ymm2, %ymm2
    xorq %r10, %r10

    movq %r11, %rcx
    testq %rcx, %rcx
    jz .Lscalar_B

.Lvec_loop_B:
    vmovupd (%r9,%r10,8), %ymm0
    vmovupd (%r8,%r10,8), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    addq $4, %r10
    decq %rcx
    jnz .Lvec_loop_B

.Lscalar_B:
    movq %rdi, %rcx
    subq %r10, %rcx
    jz .Lcompute_y

    vxorpd %xmm3, %xmm3, %xmm3
.Lscalar_loop_B:
    vmovsd (%r9,%r10,8), %xmm0
    vmovsd (%r8,%r10,8), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm3, %xmm3
    incq %r10
    decq %rcx
    jnz .Lscalar_loop_B

.Lcompute_y:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd %xmm3, %xmm2, %xmm2   # xmm2 = sum_B

    vmovsd (%r12,%rax,8), %xmm4   # tmp[i]
    vmulsd %xmm5, %xmm4, %xmm4    # alpha * tmp[i]
    vmulsd %xmm6, %xmm2, %xmm2    # beta * sum_B
    vaddsd %xmm2, %xmm4, %xmm4
    vmovsd %xmm4, (%rbp,%rax,8)   # y[i]

    addq %rdx, %r9          # row_ptr_B += stride
    incq %rax
    cmpq %rdi, %rax
    jl .Louter_B

    vzeroupper
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size gesummv, .-gesummv
