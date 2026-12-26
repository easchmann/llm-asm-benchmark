.text
.globl gemm
.type gemm, @function

gemm:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp

    movq %rdi, %r12        # r12 = ni
    movq %rsi, %r13        # r13 = nj
    movq %rdx, %r14        # r14 = nk
    movq %rcx, %r15        # r15 = C
    movq %r8, %rbx         # rbx = A
    movq %r9, %rbp         # rbp = B

    vbroadcastsd %xmm0, %ymm6   # ymm6 = alpha
    vbroadcastsd %xmm1, %ymm7   # ymm7 = beta

    imulq $8, %r13, %r10   # r10 = nj * 8
    imulq $8, %r14, %r11   # r11 = nk * 8

    xor %esi, %esi         # i = 0
.Li_loop:
    cmpq %r12, %rsi
    jge .Ldone

    # c_row = C + i * (nj*8)
    movq %rsi, %rax
    imulq %r10, %rax
    leaq (%r15,%rax), %rdx

    # a_row = A + i * (nk*8)
    movq %rsi, %rax
    imulq %r11, %rax
    leaq (%rbx,%rax), %r9

    # Scale C row by beta
    movq %rdx, %r8
    movq %r13, %rcx
    cmpq $4, %rcx
    jl .Lscale_scalar
.Lscale_vec:
    vmovupd (%r8), %ymm0
    vmulpd %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r8)
    addq $32, %r8
    subq $4, %rcx
    cmpq $4, %rcx
    jge .Lscale_vec
.Lscale_scalar:
    testq %rcx, %rcx
    jz .Lscale_done
.Lscale_scalar_loop:
    vmovsd (%r8), %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, (%r8)
    addq $8, %r8
    decq %rcx
    jnz .Lscale_scalar_loop
.Lscale_done:

    # Save c_row base on stack
    movq %rdx, 0(%rsp)

    # Loop over k
    xor %edi, %edi         # k = 0
.Lk_loop:
    cmpq %r14, %rdi
    jge .Lk_done

    # a = A[i][k] * alpha
    vmovsd (%r9), %xmm0
    vmulsd %xmm6, %xmm0, %xmm0
    vmovapd %xmm0, %xmm4         # save scalar a for remainder
    vbroadcastsd %xmm0, %ymm1

    # B_row = B + k * (nj*8)
    movq %rdi, %rax
    imulq %r10, %rax
    leaq (%rbp,%rax), %r8

    # Inner loop over j
    movq 0(%rsp), %rdx
    movq %r13, %rcx
    cmpq $4, %rcx
    jl .Lk_scalar
.Lk_vec:
    vmovupd (%rdx), %ymm0
    vmovupd (%r8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    addq $32, %rdx
    addq $32, %r8
    subq $4, %rcx
    cmpq $4, %rcx
    jge .Lk_vec
.Lk_scalar:
    testq %rcx, %rcx
    jz .Lk_inner_done
.Lk_scalar_loop:
    vmovsd (%rdx), %xmm2
    vmovsd (%r8), %xmm3
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx)
    addq $8, %rdx
    addq $8, %r8
    decq %rcx
    jnz .Lk_scalar_loop
.Lk_inner_done:

    # Advance a_row pointer and k
    addq $8, %r9
    incq %rdi
    jmp .Lk_loop
.Lk_done:

    incq %rsi
    jmp .Li_loop

.Ldone:
    vzeroupper
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
