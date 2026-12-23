.globl gemm
gemm:
    pushq %rbx
    movq %rsi, %rbx          # rbx = nj
    andq $-4, %rbx           # rbx = nj & -4 (vector end)

    # beta broadcast to ymm5
    vbroadcastsd %xmm1, %ymm5

    # rdi = ni (row counter), rcx = C, r8 = A
    movq %rdi, %rdi          # actually, rdi already = ni

.Lrow_loop:
    testq %rdi, %rdi
    jle .Ldone

    # scale C row by beta
    xorq %rax, %rax          # j = 0
    cmpq %rbx, %rax
    jge .Lscalar_init

.Lrow_scale_vec:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lrow_scale_vec

.Lscalar_init:
    cmpq %rsi, %rax
    jge .Lk_loop_init

.Lrow_scale_scalar:
    movsd (%rcx,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl .Lrow_scale_scalar

.Lk_loop_init:
    xorq %r11, %r11          # k = 0
    movq %r9, %r10           # r10 = B row pointer (row 0)

.Lk_loop:
    cmpq %rdx, %r11
    jge .Lk_done

    # s = alpha * A[i][k]
    movsd (%r8,%r11,8), %xmm2
    mulsd %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # vector part
    xorq %rax, %rax          # j = 0
    cmpq %rbx, %rax
    jge .Lscalar_loop

.Lvec_loop:
    vmovupd (%rcx,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd %ymm4, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lvec_loop

.Lscalar_loop:
    cmpq %rsi, %rax
    jge .Lnext_k

.Lscalar_update:
    movsd (%rcx,%rax,8), %xmm3
    movsd (%r10,%rax,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl .Lscalar_update

.Lnext_k:
    incq %r11
    addq %rsi, %r10          # advance B row by nj
    addq %rsi, %r10          # 8*nj = rsi*8, but we already added once? fix below

    # Actually we need 8*nj bytes, so let's recompute:
    # Instead of the above, use shlq
    subq %rsi, %r10
    leaq (%r10,%rsi,8), %r10
    jmp .Lk_loop

.Lk_done:
    # advance pointers
    addq $8, %r8             # A row += 8*nk (we use loop over rows, so need nk*8)
    imulq $8, %rdx, %rax?    # Not good – instead, keep an extra register? 
    # Fix: we need to increment A by nk*8 when next row. Use rdx=nk, multiply by 8
    movq %rdx, %rax
    shlq $3, %rax
    addq %rax, %r8

    leaq (%rcx,%rsi,8), %rcx # C row += nj*8
    decq %rdi
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %rbx
    ret
