    .text
    .p2align 4
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12              # tsteps
    testq %r12, %r12
    jle .Ldone

    leaq 0(,%rsi,8), %r14        # row stride in bytes: n*8
    movq %r14, %r15
    negq %r15                    # -n*8
    leaq -2(%rsi), %r13          # interior count m = n-2

    vbroadcastsd .LC0(%rip), %ymm7   # 0.2 in all lanes; xmm7 usable for scalar tail

.Lstep:
    # Pass 1: B(i,j) = 0.2 * (A(i,j)+A(i,j-1)+A(i,j+1)+A(i+1,j)+A(i-1,j))
    leaq 8(%rdx,%r14,1), %r8     # src = &A[1][1]
    leaq 8(%rcx,%r14,1), %r9     # dst = &B[1][1]
    movq %r13, %r11              # interior rows remaining

.Lrow_AB:
    leaq -16(%r8,%r14,1), %r10   # one past last interior column: r8 + (n-2)*8
    leaq -32(%r10), %rax         # vector loop limit
    cmpq %rax, %r8
    ja .Ltail_AB

    .p2align 4
.Lvec_AB:
    vmovupd (%r8), %ymm0             # A(i,j)
    vmovupd -8(%r8), %ymm1           # A(i,j-1)
    vmovupd 8(%r8), %ymm2            # A(i,j+1)
    vmovupd (%r8,%r14,1), %ymm3      # A(i+1,j)
    vmovupd (%r8,%r15,1), %ymm4      # A(i-1,j)
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    addq $32, %r8
    addq $32, %r9
    cmpq %rax, %r8
    jbe .Lvec_AB

.Ltail_AB:
    cmpq %r10, %r8
    jae .Lrow_AB_done
.Lscalar_AB:
    vmovsd (%r8), %xmm0
    vmovsd -8(%r8), %xmm1
    vmovsd 8(%r8), %xmm2
    vmovsd (%r8,%r14,1), %xmm3
    vmovsd (%r8,%r15,1), %xmm4
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, (%r9)
    addq $8, %r8
    addq $8, %r9
    cmpq %r10, %r8
    jb .Lscalar_AB

.Lrow_AB_done:
    addq $16, %r8                  # m*8 + 16 == n*8, advance to next row's column 1
    addq $16, %r9
    subq $1, %r11
    jne .Lrow_AB

    # Pass 2: A(i,j) = 0.2 * (B(i,j)+B(i,j-1)+B(i,j+1)+B(i+1,j)+B(i-1,j))
    leaq 8(%rcx,%r14,1), %r8     # src = &B[1][1]
    leaq 8(%rdx,%r14,1), %r9     # dst = &A[1][1]
    movq %r13, %r11              # interior rows remaining

.Lrow_BA:
    leaq -16(%r8,%r14,1), %r10
    leaq -32(%r10), %rax
    cmpq %rax, %r8
    ja .Ltail_BA

    .p2align 4
.Lvec_BA:
    vmovupd (%r8), %ymm0             # B(i,j)
    vmovupd -8(%r8), %ymm1           # B(i,j-1)
    vmovupd 8(%r8), %ymm2            # B(i,j+1)
    vmovupd (%r8,%r14,1), %ymm3      # B(i+1,j)
    vmovupd (%r8,%r15,1), %ymm4      # B(i-1,j)
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    addq $32, %r8
    addq $32, %r9
    cmpq %rax, %r8
    jbe .Lvec_BA

.Ltail_BA:
    cmpq %r10, %r8
    jae .Lrow_BA_done
.Lscalar_BA:
    vmovsd (%r8), %xmm0
    vmovsd -8(%r8), %xmm1
    vmovsd 8(%r8), %xmm2
    vmovsd (%r8,%r14,1), %xmm3
    vmovsd (%r8,%r15,1), %xmm4
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, (%r9)
    addq $8, %r8
    addq $8, %r9
    cmpq %r10, %r8
    jb .Lscalar_BA

.Lrow_BA_done:
    addq $16, %r8
    addq $16, %r9
    subq $1, %r11
    jne .Lrow_BA

    subq $1, %r12
    jne .Lstep

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .quad 0x3fc999999999999a     # 0.2

    .section .note.GNU-stack,"",@progbits
