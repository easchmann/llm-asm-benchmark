# gemm: C = alpha*A*B + beta*C
# A: ni x nk, B: nk x nj, C: ni x nj, row-major, doubles.
# System V AMD64: ni=rdi, nj=rsi, nk=rdx, C=rcx, A=r8, B=r9, alpha=xmm0, beta=xmm1
        .text
        .globl  gemm
        .type   gemm, @function
        .p2align 4
gemm:
        push    %rbx
        # ymm5 = beta broadcast to all 4 lanes
        vbroadcastsd %xmm1, %ymm5
        # rbx = nj & -4 : end of the 4-wide vector part over columns
        mov     %rsi, %rbx
        and     $-4, %rbx
.Lrow:                              # rdi = rows remaining, rcx = C row, r8 = A row
        # ---- C row *= beta : vector part ----
        xor     %eax, %eax          # j = 0
        cmp     %rbx, %rax
        jae     .Lbeta_scalar
.Lbeta_vec:
        vmulpd  (%rcx,%rax,8), %ymm5, %ymm3
        vmovupd %ymm3, (%rcx,%rax,8)
        add     $4, %rax
        cmp     %rbx, %rax
        jb      .Lbeta_vec
.Lbeta_scalar:                      # tail columns (scalar)
        cmp     %rsi, %rax
        jae     .Lbeta_done
.Lbeta_s:
        vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)
        add     $1, %rax
        cmp     %rsi, %rax
        jb      .Lbeta_s
.Lbeta_done:
        # ---- accumulate alpha*A[i][k]*B[k][:] over k ----
        xor     %r11d, %r11d        # k = 0
        mov     %r9, %r10           # r10 = &B[k][0]
.Lk:
        vmulsd  (%r8,%r11,8), %xmm0, %xmm2   # s = alpha * A[i][k]
        vbroadcastsd %xmm2, %ymm2           # s in all 4 lanes
        xor     %eax, %eax                  # j = 0
        cmp     %rbx, %rax
        jae     .Lk_scalar
.Lk_vec:
        vmulpd  (%r10,%rax,8), %ymm2, %ymm3 # s * B[k][j..j+3]
        vaddpd  (%rcx,%rax,8), %ymm3, %ymm4 # + C[i][j..j+3]
        vmovupd %ymm4, (%rcx,%rax,8)
        add     $4, %rax
        cmp     %rbx, %rax
        jb      .Lk_vec
.Lk_scalar:
        cmp     %rsi, %rax
        jae     .Lk_next
.Lk_s:
        vmulsd  (%r10,%rax,8), %xmm2, %xmm3 # s * B[k][j]
        vaddsd  (%rcx,%rax,8), %xmm3, %xmm4 # + C[i][j]
        vmovsd  %xmm4, (%rcx,%rax,8)
        add     $1, %rax
        cmp     %rsi, %rax
        jb      .Lk_s
.Lk_next:
        # here rax == nj (inner loops stop exactly at rsi)
        shl     $3, %rax            # 8*nj
        add     %rax, %r10          # advance B row pointer by 8*nj
        add     $1, %r11            # k++
        cmp     %rdx, %r11
        jb      .Lk
        # advance C row by 8*nj (still in rax) and A row by 8*nk
        add     %rax, %rcx
        mov     %rdx, %rax
        shl     $3, %rax            # 8*nk
        add     %rax, %r8
        sub     $1, %rdi
        jnz     .Lrow
        vzeroupper
        pop     %rbx
        ret
        .size   gemm, .-gemm
