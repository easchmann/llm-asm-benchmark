.section .text
.globl gemm
gemm:
    pushq %rbx

    # rbx = nj & -4  (floor to multiple of 4)
    movq %rsi, %rbx
    andq $-4, %rbx

    # Broadcast beta to ymm5
    vbroadcastsd %xmm1, %ymm5

    # Outer loop over rows i
    xorq %rdi, %rdi            # i = 0
.Lrow_loop:
    cmpq %rdi, %rdi
    jge .Lrow_done

    # Current row pointers
    movq %rcx, %r10            # temp for C row pointer
    # Vector scale by beta
    xorq %rax, %rax            # j = 0
.Lbeta_vec:
    cmpq %rbx, %rax
    jge .Lbeta_scalar
    vmovupd (%r10,%rax,8), %ymm0   # load C[i][j..j+3]
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax,8)
    addq $4, %rax
    jmp .Lbeta_vec

.Lbeta_scalar:
    cmpq %rsi, %rax
    jge .Lbeta_done
    vmovsd (%r10,%rax,8), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rax,8)
    incq %rax
    jmp .Lbeta_scalar

.Lbeta_done:
    # Now the k loop
    xorq %r11, %r11            # k = 0
    movq %r8, %r9              # A row pointer for k loop

.Lk_loop:
    cmpq %rdx, %r11
    jge .Lk_done

    # s = alpha * A[i][k]
    vmovsd (%r9,%r11,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Pointer to B row k: B + k*nj
    movq %rsi, %r10
    imulq %r11, %r10
    leaq (%r9, %r10,8), %r10   # note: we used %r9 as temporary, fix later

    # Vector part over j
    xorq %rax, %rax            # j = 0
.Lvec:
    cmpq %rbx, %rax
    jge .Lscalar
    # load C[i][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm3
    # load B[k][j..j+3]
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    jmp .Lvec

.Lscalar:
    cmpq %rsi, %rax
    jge .Lscalar_done
    # scalar
    vmovsd (%rcx,%rax,8), %xmm3
    vmovsd (%r10,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%rax,8)
    incq %rax
    jmp .Lscalar

.Lscalar_done:
    incq %r11
    jmp .Lk_loop

.Lk_done:
    # advance row pointers: C += nj*8, A += nk*8
    imulq $8, %rsi, %r10
    addq %r10, %rcx
    imulq $8, %rdx, %r10
    addq %r10, %r8

    incq %rdi
    jmp .Lrow_loop

.Lrow_done:
    vzeroupper
    popq %rbx
    ret
