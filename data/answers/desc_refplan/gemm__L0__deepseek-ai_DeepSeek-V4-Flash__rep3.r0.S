    .text
    .globl  gemm

gemm:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx          # rbx = nj & ~3

    vbroadcastsd %xmm1, %ymm5  # ymm5 = beta broadcast

    xorl    %edi, %edi         # i = 0
.Lrow_loop:
    cmpq    %rdi, %rdi         # just to reset flags (optional)
    cmpq    %rsi, %rdi
    jae     .Ldone

    # Scale C[i][*] by beta
    xorl    %eax, %eax
.Lscale_vec:
    cmpq    %rbx, %rax
    jge     .Lscale_scalar
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lscale_vec

.Lscale_scalar:
    cmpq    %rsi, %rax
    jge     .Lk_loop_setup
    movsd   (%rcx,%rax,8), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscale_scalar

.Lk_loop_setup:
    movq    %r9, %r10          # r10 = B
    xorl    %r11d, %r11d       # k = 0

.Lk_loop:
    cmpq    %rdx, %r11
    jge     .Lnext_row

    # s = alpha * A[i][k]
    movsd   (%r8,%r11,8), %xmm3
    mulsd   %xmm0, %xmm3
    vbroadcastsd %xmm3, %ymm2  # ymm2 = s broadcast

    xorl    %eax, %eax
.Lvec_k:
    cmpq    %rbx, %rax
    jge     .Lscalar_k
    vmovupd (%rcx,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lvec_k

.Lscalar_k:
    cmpq    %rsi, %rax
    jge     .Lk_inc
    movsd   (%rcx,%rax,8), %xmm3
    movsd   (%r10,%rax,8), %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscalar_k

.Lk_inc:
    incq    %r11
    addq    %rsi, %r10         # B row pointer += nj
    imulq   $8, %rsi, %rcx
    # Actually we should advance by 8*nj each k increment, but we already did above:
    # Revert rcx since we did not change it yet.
    # Simpler: advance r10 correctly (we already added nj above, but we need 8*nj)
    # So let's adjust by subtracting the nj we added and instead add 8*nj

    # Correction: fix r10 advancement
    subq    %rsi, %r10
    imulq   $8, %rsi, %rax
    addq    %rax, %r10
    jmp     .Lk_loop

.Lnext_row:
    addq    $1, %rdi
    imulq   $8, %rsi, %rax
    addq    %rax, %rcx        # C pointer += 8*nj
    imulq   $8, %rdx, %rax
    addq    %rax, %r8         # A pointer += 8*nk
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %rbx
    ret
