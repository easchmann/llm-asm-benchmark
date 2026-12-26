.section .text
.globl gemm
gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save original values we need
    movq %rdi, %r12            # r12 = ni
    movq %rsi, %r13            # r13 = nj
    movq %rdx, %r14            # r14 = nk
    movq %rcx, %r15            # r15 = C (current row)
    
    # rbx = nj & -4  (floor to multiple of 4)
    movq %rsi, %rbx
    andq $-4, %rbx

    # Broadcast beta to ymm5
    vbroadcastsd %xmm1, %ymm5

    # Outer loop over rows i
    xorq %rdi, %rdi            # i = 0
.Lrow_loop:
    cmpq %r12, %rdi
    jge .Lrow_done

    # Current row pointers
    movq %r15, %r10            # r10 = C row pointer
    movq %r8, %r11             # r11 = A row pointer (use r8-relative)
    
    # Scale C row by beta
    # Vector part
    movq %r15, %r10
    xorq %rax, %rax            # j = 0
.Lbeta_vec:
    cmpq %rbx, %rax
    jge .Lbeta_scalar
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%r10,%rax,8)
    addq $4, %rax
    jmp .Lbeta_vec

.Lbeta_scalar:
    cmpq %r13, %rax
    jge .Lbeta_done
    vmovsd (%r10,%rax,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, (%r10,%rax,8)
    incq %rax
    jmp .Lbeta_scalar

.Lbeta_done:
    # k loop
    xorq %r10, %r10            # k = 0
.Lk_loop:
    cmpq %r14, %r10
    jge .Lk_done

    # s = alpha * A[i][k]
    vmovsd (%r11,%r10,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Pointer to B row k: B + k*nj
    movq %r13, %rcx
    imulq %r10, %rcx
    leaq (%r9,%rcx,8), %rcx   # rcx = B + k*nj

    # Vector part over j
    xorq %rax, %rax            # j = 0
.Lvec:
    cmpq %rbx, %rax
    jge .Lscalar
    vmovupd (%r15,%rax,8), %ymm3   # C[i][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm4   # B[k][j..j+3]
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%rax,8)
    addq $4, %rax
    jmp .Lvec

.Lscalar:
    cmpq %r13, %rax
    jge .Lscalar_done
    vmovsd (%r15,%rax,8), %xmm3
    vmovsd (%rcx,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r15,%rax,8)
    incq %rax
    jmp .Lscalar

.Lscalar_done:
    incq %r10
    jmp .Lk_loop

.Lk_done:
    # advance row pointers: C += nj*8, A += nk*8
    imulq $8, %r13, %rcx
    addq %rcx, %r15
    imulq $8, %r14, %rcx
    addq %rcx, %r8

    incq %rdi
    jmp .Lrow_loop

.Lrow_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
