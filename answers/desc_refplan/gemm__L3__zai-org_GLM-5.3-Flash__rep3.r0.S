# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# C = beta*C + alpha*A*B, row-major, AVX (no FMA, no AVX-512).

    .text
    .globl gemm
    .p2align 4
gemm:
    push %rbx                       # callee-saved

    # Register map (SysV inputs):
    #   rdi = ni (rows remaining)      rsi = nj
    #   rdx = nk                       rcx = C
    #   r8  = A                        r9  = B
    #   xmm0 = alpha                   xmm1 = beta
    #
    # Converted working registers:
    #   rbx = 8*(nj & -4)  byte length of the vector part of each row
    #   rsi = 8*nj         byte length of each row (C/B stride)
    #   rdx = 8*nk         byte length of each A row (A stride)
    #   rcx = current row of C (advance by rsi per row)
    #   r8  = current row of A (advance by rdx per row)
    #   r9  = base of B
    #   r10 = row k of B (advance by rsi per k)
    #   r11 = 8*k (byte offset into A row / k counter)
    #   rax = 8*j (byte column offset within a row)
    #   ymm5 = beta broadcast in 4 lanes
    #   ymm2 = broadcast of alpha*A[i][k]
    #   ymm3, ymm4 / xmm3, xmm4 = temporaries

    mov %rsi, %rbx
    and $-4, %rbx                   # nj & -4 (number of vector columns)
    shl $3, %rbx                    # in bytes
    shl $3, %rsi                    # 8*nj
    shl $3, %rdx                    # 8*nk
    vbroadcastsd %xmm1, %ymm5       # beta in all four lanes

.Lrow:                              # per row i of C
    # ---- scale the row by beta: vector part ----
    xor %eax, %eax
.Lbetav:
    cmp %rbx, %rax
    jae .Lbetas
    vmovupd (%rcx,%rax), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax)
    add $32, %rax
    jmp .Lbetav
.Lbetas:                            # beta scaling: scalar tail columns
    cmp %rsi, %rax
    jae .Lkinit
    movsd (%rcx,%rax), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rcx,%rax)
    add $8, %rax
    jmp .Lbetas

.Lkinit:
    xor %r11d, %r11d                # k = 0
    mov %r9, %r10                   # row 0 of B

.Lkloop:                            # per k
    # s = alpha * A[i][k], broadcast to 4 lanes
    movsd (%r8,%r11), %xmm2
    mulsd %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # ---- C[i][j..j+3] += s * B[k][j..j+3] : vector part ----
    xor %eax, %eax
.Ljv:
    cmp %rbx, %rax
    jae .Ljs
    vmovupd (%r10,%rax), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%rcx,%rax), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax)
    add $32, %rax
    jmp .Ljv
.Ljs:                               # scalar tail columns
    cmp %rsi, %rax
    jae .Lkdone
    movsd (%r10,%rax), %xmm3
    mulsd %xmm2, %xmm3
    addsd (%rcx,%rax), %xmm3
    movsd %xmm3, (%rcx,%rax)
    add $8, %rax
    jmp .Ljs

.Lkdone:
    add %rsi, %r10                  # next row of B
    add $8, %r11                    # k++
    cmp %rdx, %r11
    jb .Lkloop

    add %rsi, %rcx                  # next row of C
    add %rdx, %r8                   # next row of A
    dec %rdi                        # one row fewer
    jnz .Lrow

    pop %rbx
    vzeroupper
    ret
