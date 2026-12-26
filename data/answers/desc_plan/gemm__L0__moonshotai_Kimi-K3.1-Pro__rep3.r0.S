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

    # Save dimensions and persistent base pointers.
    movq %rdi, %r12             # r12 = ni, rows remaining
    movq %rdx, %r14             # r14 = nk
    movq %rcx, %r15             # r15 = current C row
    movq %r8, %rbx              # rbx = current A row
    movq %r9, %rbp              # rbp = original B base

    # rsi = 8*nj, r13 = 8*(nj rounded down to a multiple of 4).
    movq %rsi, %r13
    andq $-4, %r13
    shlq $3, %r13
    shlq $3, %rsi

    # Replicate alpha and beta without depending on incoming upper lanes.
    vshufpd $0, %xmm0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0
    vshufpd $0, %xmm1, %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1

.Lrow_loop:
    leaq (%r15,%r13), %r9       # End of vectorized part of C row
    leaq (%r15,%rsi), %rcx      # End of complete C row

    # Scale the current C row by beta.
    movq %r15, %r10
.Lscale_vector:
    cmpq %r9, %r10
    je .Lscale_scalar
    vmovupd (%r10), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10)
    addq $32, %r10
    jmp .Lscale_vector

.Lscale_scalar:
    cmpq %rcx, %r10
    je .Lstart_k
    vmovsd (%r10), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r10)
    addq $8, %r10
    jmp .Lscale_scalar

.Lstart_k:
    xorl %edx, %edx             # k = 0
    movq %rbp, %r8              # r8 = B row zero

.Lk_loop:
    # Scalar t = alpha * A[i,k], followed by replication in ymm2.
    vmulsd (%rbx,%rdx,8), %xmm0, %xmm2
    vshufpd $0, %xmm2, %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2

    movq %r15, %r10             # Current C address
    movq %r8, %r11              # Current B address

.Laccumulate_vector:
    cmpq %r9, %r10
    je .Laccumulate_scalar
    vmovupd (%r11), %ymm3
    vmulpd %ymm3, %ymm2, %ymm3  # t * B[k,j:j+3]
    vmovupd (%r10), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r10)
    addq $32, %r10
    addq $32, %r11
    jmp .Laccumulate_vector

.Laccumulate_scalar:
    cmpq %rcx, %r10
    je .Lk_done
    vmovsd (%r11), %xmm3
    vmulsd %xmm3, %xmm2, %xmm3
    vmovsd (%r10), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r10)
    addq $8, %r10
    addq $8, %r11
    jmp .Laccumulate_scalar

.Lk_done:
    incq %rdx
    addq %rsi, %r8              # Next B row
    cmpq %r14, %rdx
    jne .Lk_loop

    addq %rsi, %r15             # Next C row
    leaq (%rbx,%r14,8), %rbx    # Next A row
    decq %r12
    jne .Lrow_loop

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size gemm, .-gemm

.section .note.GNU-stack,"",@progbits
