    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    vzeroupper

    # rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
    # xmm0 = alpha, xmm1 = beta

    # rbx = nj & ~3  (vector column limit)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Broadcast beta to ymm5
    vbroadcastsd %xmm1, %ymm5

    # Save original registers we need for outer loop
    movq    %rdi, %r12         # save ni in r12
    movq    %rdx, %r13         # save nk in r13

    # Outer row loop over i (using rdi as loop counter)
    xorl    %edi, %edi          # i = 0
.Lrow_loop:
    cmpq    %r12, %rdi         # i < ni?
    jge     .Ldone

    # ---- Scale C row by beta ----
    xorl    %eax, %eax          # j = 0

    # Vector part: j = 0; j < rbx; j += 4
    cmpq    %rbx, %rax
    jge     .Lscalar_scale
.Lvector_scale:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvector_scale

.Lscalar_scale:
    # Scalar part: j = rbx; j < nj; j++
    cmpq    %rsi, %rax
    jge     .Ldone_scale
.Lscalar_scale_loop:
    movsd   (%rcx,%rax,8), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscalar_scale_loop

.Ldone_scale:

    # ---- Compute C += alpha * A[i][k] * B[k][*] for all k ----
    xorl    %r11d, %r11d        # k = 0
    movq    %r9, %r10            # r10 = B pointer (row 0)

.Lk_loop:
    cmpq    %r13, %r11          # k < nk?
    jge     .Lnext_row

    # s = alpha * A[i][k]  (store in xmm2 as scalar for later)
    movsd   (%r8,%r11,8), %xmm2
    mulsd   %xmm0, %xmm2

    # Broadcast s to ymm2 for vector part
    vbroadcastsd %xmm2, %ymm2

    # Vector part over j: j = 0; j < rbx; j += 4
    xorl    %eax, %eax
    cmpq    %rbx, %rax
    jge     .Lscalar_k
.Lvector_k:
    vmovupd (%rcx,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvector_k

.Lscalar_k:
    # Scalar part: j = rbx; j < nj; j++
    cmpq    %rsi, %rax
    jge     .Ldone_k
.Lscalar_k_loop:
    movsd   (%rcx,%rax,8), %xmm3
    movsd   (%r10,%rax,8), %xmm4
    mulsd   %xmm2, %xmm4       # uses scalar xmm2 (s)
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscalar_k_loop

.Ldone_k:
    # Advance to next k: B row advances by nj, A column by 1
    incq    %r11
    addq    %rsi, %r10          # B += nj
    jmp     .Lk_loop

.Lnext_row:
    # Advance C row and A row
    addq    %rsi, %rcx          # C += nj
    addq    %r13, %r8           # A += nk
    incq    %rdi                # i++
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemm, .-gemm
