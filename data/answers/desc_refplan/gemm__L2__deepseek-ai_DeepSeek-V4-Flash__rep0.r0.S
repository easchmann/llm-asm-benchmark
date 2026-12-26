.text
.globl gemm
gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    vzeroupper

    # Parameters: rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
    # xmm0=alpha, xmm1=beta
    movq %rdi, %r15          # save ni
    movq %rcx, %r12          # save C original
    movq %r8, %r13           # save A original
    movq %r9, %r14           # save B original

    vbroadcastsd %xmm1, %ymm5  # beta broadcast

    xorq %rbx, %rbx          # i = 0
.Lrow_loop:
    cmpq %rbx, %r15
    jge .Ldone

    # Compute C[i] pointer
    movq %r12, %rcx
    movq %rbx, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    addq %rax, %rcx

    # Scale C row by beta
    xorq %rdi, %rdi          # j = 0, vector counter
.Lscale_vec:
    cmpq %rdi, %rsi
    jge .Lscale_scalar
    vmovupd (%rcx,%rdi,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rdi,8)
    addq $4, %rdi
    jmp .Lscale_vec
.Lscale_scalar:
    cmpq %rdi, %rsi
    jge .Lscale_done
    movsd (%rcx,%rdi,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rcx,%rdi,8)
    incq %rdi
    jmp .Lscale_scalar
.Lscale_done:

    # k loop
    xorq %r8, %r8            # k = 0
    movq %r14, %r9           # B row pointer
.Lk_loop:
    cmpq %r8, %rdx
    jge .Lnext_row

    # Load alpha * A[i][k]
    movq %r13, %rax
    movq %rbx, %r10
    imulq %rdx, %r10         # i*nk
    addq %r8, %r10
    shlq $3, %r10
    addq %r10, %rax
    movsd (%rax), %xmm3
    mulsd %xmm0, %xmm3
    vbroadcastsd %xmm3, %ymm2

    # Vector part
    xorq %rdi, %rdi          # j = 0
.Lj_vec:
    cmpq %rdi, %rsi
    jge .Lj_scalar
    vmovupd (%rcx,%rdi,8), %ymm3
    vmovupd (%r9,%rdi,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rdi,8)
    addq $4, %rdi
    jmp .Lj_vec

.Lj_scalar:
    cmpq %rdi, %rsi
    jge .Lk_next
    movsd (%rcx,%rdi,8), %xmm3
    movsd (%r9,%rdi,8), %xmm4
    mulsd %xmm0, %xmm4       # alpha*B[k][j] (but we want s*B, s=alpha*A[i][k])
    # We need s = alpha*A[i][k], then s*B. We already have s in xmm2 (broadcast)
    # Use scalar version correctly:
    movsd %xmm2, %xmm4       # B[k][j] (but we overwrote it; need to reload)
    # Fix: reload B value
    movsd (%r9,%rdi,8), %xmm4
    mulsd %xmm2, %xmm4       # s*B
    addsd %xmm4, %xmm3       # C + s*B
    movsd %xmm3, (%rcx,%rdi,8)
    incq %rdi
    jmp .Lj_scalar

.Lk_next:
    incq %r8
    movq %rsi, %rax
    shlq $3, %rax
    addq %rax, %r9           # advance B row by nj*8
    jmp .Lk_loop

.Lnext_row:
    incq %rbx
    movq %rdx, %rax
    shlq $3, %rax
    addq %rax, %r13          # advance A row by nk*8
    jmp .Lrow_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    vzeroupper
    ret
