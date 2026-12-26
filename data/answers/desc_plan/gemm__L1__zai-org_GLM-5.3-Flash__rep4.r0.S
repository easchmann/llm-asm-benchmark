# gemm: C = beta*C + alpha*A*B, row-major, double precision
# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C,
#           const double *A, const double *B)
#
# System V: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta,
#           rcx=C, r8=A, r9=B
#
# For each row i of C:
#   scale the row by beta,
#   then for each k, broadcast alpha*A[i][k] and do an axpy of the B row
#   into the C row. Rounding order matches the scalar reference exactly
#   (mul-then-add per k, beta pass first). AVX only, no FMA, no AVX-512.

    .text
    .globl gemm
gemm:
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 8                  # rsp now 16-byte aligned

    # Clobbered-by-call (volatile, but we make no calls): rax, rcx, rdx,
    # rdi, rsi, r10, r11, xmm/ymm scratch.
    mov     rbp, rcx                # rbp = C base
    mov     rbx, rsi                # rbx = nj (kept for clarity)
    mov     r14, rdx               # r14 = nk
    lea     r15, [rsi*8]            # r15 = nj*8 = C/B row stride in bytes
    vbroadcastsd ymm3, xmm1        # ymm3 = beta in all lanes

    # Per-row state:
    #   rdi = remaining row count
    #   r12 = current C row pointer
    #   r13 = current A row pointer
    # rax, rdx, rsi, r10, r11, rcx are scratch/loop variables.
.Lrow_loop:
    mov     r10, r15               # r10 = row length in bytes
    xor     ebp, ebp               # rbp = byte offset within row (0)
    test    r10, r10
    je      .Lscale_done

.Lscale_vec:                        # scale 4 doubles at a time
    cmp     rbp, r10
    jae     .Lscale_tail
    vmovups ymm6, [r12+rbp]
    vmulpd  ymm6, ymm6, ymm3
    vmovups [r12+rbp], ymm6
    add     rbp, 32
    jmp     .Lscale_vec

.Lscale_tail:                       # scale remaining 1-3 doubles (or nj<4 all)
    cmp     rbp, r10
    jae     .Lscale_done
    vmovsd  xmm6, [r12+rbp]
    vmulsd  xmm6, xmm6, xmm1
    vmovsd  [r12+rbp], xmm6
    add     rbp, 8
    jmp     .Lscale_tail

.Lscale_done:
    xor     ecx, ecx                # rcx = k, 0 .. nk-1
.Lk_loop:
    cmp     rcx, r14
    jae     .Lnext_row

    # s = alpha * A[i][k], broadcast to all lanes
    vmovsd  xmm4, [r13+rcx*8]       # A[i][k] (scale of 8 is legal)
    vmulsd  xmm4, xmm4, xmm0        # alpha * A[i][k]
    vbroadcastsd ymm5, xmm4         # ymm5 = s in all lanes (lane0 = s)

    # rax = &B[k][0] = B + 8*nk? no: B + k*(nj*8) = r9 + k*r15
    imul    rax, rcx, r15
    add     rax, r9

    xor     ebp, ebp                # ymm7m = byte offset within row (0)
.Lacc_vec:                          # accumulate 4 columns at a time
    cmp     ebp, r10d
    jae     .Lacc_tail
    vmovups ymm7, [rax+rbp]         # B[k][j..j+3]
    vmulpd  ymm8, ymm5, ymm7        # s * B[k][j..j+3]
    vmovups ymm6, [r12+rbp]         # C[i][j..j+3]
    vaddpd  ymm6, ymm6, ymm8
    vmovups [r12+rbp], ymm6
    add     rbp, 32
    jmp     .Lacc_vec

.Lacc_tail:                         # remaining 1-3 columns
    cmp     ebp, r10d
    jae     .Lk_next
    vmovsd  xmm7, [rax+rbp]         # B[k][j]
    vmulsd  xmm7, xmm7, xmm5        # s * B[k][j] (low lane of ymm5 = s)
    vmovsd  xmm6, [r12+rbp]         # C[i][j]
    vaddsd  xmm6, xmm6, xmm7
    vmovsd  [r12+rbp], xmm6
    add     rbp, 8
    jmp     .Lacc_tail

.Lk_next:
    add     rcx, 1
    jmp     .Lk_loop

.Lnext_row:
    add     r12, r15                # advance C row pointer
    lea     r13, [r13+r14*8]        # advance A row pointer by 8*nk
    dec     rdi
    jnz     .Lrow_loop

    add     rsp, 8
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret

    # dead code kept out; identifying junk label removed
    nop

.Lacc_end_unused:
    rdx_unused_marker:
    nop
