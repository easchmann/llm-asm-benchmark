# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V argument registers:
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B
#
# for (long i = 0; i < ni; i++) {
#     for (long j = 0; j < nj; j++)
#         C[i*nj + j] *= beta;
#     for (long k = 0; k < nk; k++)
#         for (long j = 0; j < nj; j++)
#             C[i*nj + j] += alpha * A[i*nk + k] * B[k*nj + j];
# }
#
# Working registers:
#   rbx  : callee-saved; nj & -4 (end of the 4-wide vector part)
#   rbp  : callee-saved; scalar column index for the tail columns
#   rdi  : remaining row count
#   rcx  : current row of C (advances by 8*nj per row)
#   r8   : current row of A (advances by 8*nk per row)
#   r11  : loop counter k
#   r10  : pointer to row k of B (starts at B, advances 8*nj per k)
#   rax  : vector column index j
#   ymm5 : beta broadcast to 4 lanes
#   xmm1 : beta (kept for the scalar tail)
#   xmm0 : alpha (kept for the scalar products)
#   xmm2/ymm2 : broadcast of alpha * A[i][k]
#   xmm3, xmm4, ymm3, ymm4 : temporaries

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        push    rbx
        push    rbp

        vbroadcastss    ymm5, xmm1      # ymm5 = beta in all 4 lanes
        mov     rbx, rsi                # rbx = nj
        and     rbx, -4                 # rbx = nj & -4 (vector part length)
        test    rdi, rdi
        jz      .Ldone

.Lrow:                                  # ---- row i of C ----
        # 1) scale the row by beta
        xor     eax, eax                # j = 0
.Lscale_vec:
        cmp     rax, rbx
        jae     .Lscale_scal
        vmovupd ymm3, [rcx + rax*8]     # C[i][j..j+3]
        vmulpd  ymm3, ymm3, ymm5
        vmovupd [rcx + rax*8], ymm3
        add     rax, 4
        jmp     .Lscale_vec
.Lscale_scal:
        mov     rbp, rbx                # j = rbx (start of the tail)
.Lscale_tail:
        cmp     rbp, rsi
        jae     .Lk_init
        vmulpd  xmm3, xmm1, [rcx + rbp*8]   # beta * C[i][j]
        vmovsd  [rcx + rbp*8], xmm3
        inc     rbp
        jmp     .Lscale_tail

.Lk_init:
        xor     r11d, r11d              # k = 0
        mov     r10, r9                 # r10 = &B[0][0]

.Lk_loop:
        cmp     r11, rdx
        jae     .Lk_end
        # s = alpha * A[i][k]
        vmulpd  xmm2, xmm0, [r8 + r11*8]
        vbroadcastss    ymm2, xmm2      # s in all 4 lanes

        # vector part: j in [0, rbx) step 4
        xor     eax, eax                # j = 0
.Lvec_loop:
        cmp     rax, rbx
        jae     .Lscal_loop
        vmulpd  ymm4, ymm2, [r10 + rax*8]   # s * B[k][j..j+3]
        vaddpd  ymm3, ymm4, [rcx + rax*8]   # + C[i][j..j+3]
        vmovupd [rcx + rax*8], ymm3
        add     rax, 4
        jmp     .Lvec_loop

        # scalar tail: j in [rbx, nj)
.Lscal_loop:
        mov     rbp, rbx
.Lscal:
        cmp     rbp, rsi
        jae     .Lk_next
        vmulpd  xmm4, xmm2, [r10 + rbp*8]   # s * B[k][j]
        vaddsd  xmm4, xmm4, [rcx + rbp*8]   # + C[i][j]
        vmovsd  [rcx + rbp*8], xmm4
        inc     rbp
        jmp     .Lscal

.Lk_next:
        lea     r10, [r10 + rsi*8]      # advance B row pointer by 8*nj
        inc     r11
        jmp     .Lk_loop

.Lk_end:
        lea     rcx, [rcx + rsi*8]      # advance C row pointer by 8*nj
        lea     r8,  [r8  + rdx*8]      # advance A row pointer by 8*nk
        dec     rdi
        jnz     .Lrow

.Ldone:
        pop     rbp
        pop     rbx
        vzeroupper
        ret
        .size   gemm, . - gemm
