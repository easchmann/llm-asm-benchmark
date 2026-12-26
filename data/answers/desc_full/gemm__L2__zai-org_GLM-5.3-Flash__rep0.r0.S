# gemm.S — C = alpha*A*B + beta*C
# A: ni x nk, B: nk x nj, C: ni x nj, all row-major, doubles.
#
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64: ni=rdi, nj=rsi, nk=rdx, alpha=xmm0, beta=xmm1,
#                 C=rcx, A=r8, B=r9
#
# Strategy: for every row i of C, compute
#   C[i,:] = alpha * (sum_k A[i,k] * B[k,:]) + beta * C[i,:]
# Columns are processed 4 at a time with AVX (a ymm accumulator per
# 4-column block, k-loop inside), leftover columns (< 4) are done
# scalar. All memory loads/stores of vectors use unaligned moves, so
# no alignment assumptions are made.

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        # --- load arguments into long-lived registers -----------------
        # rdi = ni (row loop counter, decremented in place)
        # rbx = nj (number of columns)
        # rdx = nk (kept untouched, copied for each k loop)
        # rbp = current C row pointer (walks the whole C array)
        # r13 = current A row base pointer
        # r14 = B base pointer
        # r15 = nj*8 (row stride of B / C in bytes)
        # ymm8 = alpha broadcast, ymm9 = beta broadcast
        vmovddup %xmm0, %ymm8           # ymm8 = alpha in all lanes
        vmovddup %xmm1, %ymm9           # ymm9 = beta in all lanes
        mov     %rsi, %rbx              # rbx = nj
        mov     %rsi, %r15
        shl     $3, %r15                # r15 = 8*nj
        mov     %rcx, %rbp              # rbp = C
        mov     %r8,  %r13              # r13 = A
        mov     %r9,  %r14              # r14 = B

.Lrow_loop:
        mov     %rbx, %r11              # r11 = columns remaining in this row
        mov     %r14, %rcx              # rcx = B pointer of current column
.Lvec_block:
        cmp     $4, %r11
        jl      .Ltail_check            # fewer than 4 columns left -> scalar

        # ---- 4-column block: acc = sum_k A[i,k] * B[k, j..j+3] --------
        vxorps  %ymm5, %ymm5, %ymm5     # accumulator = 0
        mov     %r13, %r12              # r12 walks A row (element per k)
        mov     %rcx, %r10              # r10 walks B (row stride = r15)
        mov     %rdx, %rax              # rax = k counter = nk
.Lv_k:
        vbroadcastsd (%r12), %ymm4      # ymm4 = A[i,k] in all lanes
        vmovupd (%r10), %ymm6           # ymm6 = B[k][j..j+3] (unaligned ok)
        vmulpd  %ymm4, %ymm6, %ymm6     # ymm6 = A[i,k] * B[k][j..j+3]
        vaddpd  %ymm6, %ymm5, %ymm5     # acc += ymm6
        add     $8, %r12
        add     %r15, %r10              # next row of B (same columns)
        dec     %rax
        jnz     .Lv_k

        # ---- combine: C[...] = alpha*acc + beta*C[...] ----------------
        vmulpd  %ymm8, %ymm5, %ymm5     # alpha * acc
        vmovupd (%rbp), %ymm6           # current C values (unaligned ok)
        vmulpd  %ymm9, %ymm6, %ymm6     # beta * C
        vaddpd  %ymm6, %ymm5, %ymm5
        vmovupd %ymm5, (%rbp)
        add     $32, %rbp               # advance C by 4 doubles
        add     $32, %rcx               # advance B column pointer
        sub     $4, %r11
        jmp     .Lvec_block

.Ltail_check:
        test    %r11, %r11
        jz      .Lrow_end

        # ---- scalar tail: 1..3 remaining columns ----------------------
.Ls_col:
        vxorps  %xmm5, %xmm5, %xmm5     # scalar accumulator = 0
        mov     %r13, %r12
        mov     %rcx, %r10
        mov     %rdx, %rax              # rax = nk
.Ls_k:
        vmovsd  (%r12), %xmm4           # A[i,k]
        vmovsd  (%r10), %xmm6           # B[k][j]
        vmulsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5     # acc += A[i,k]*B[k][j]
        add     $8, %r12
        add     %r15, %r10
        dec     %rax
        jnz     .Ls_k

        vmulsd  %xmm8, %xmm5, %xmm5     # alpha * acc  (low lane of ymm8)
        vmovsd  (%rbp), %xmm6           # current C value
        vmulsd  %xmm9, %xmm6, %xmm6     # beta * C
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  %xmm5, (%rbp)
        add     $8, %rbp
        add     $8, %rcx
        dec     %r11
        jnz     .Ls_col

.Lrow_end:
        # rbp has now advanced by exactly 8*nj bytes -> points at next
        # C row; nothing extra to add there.
        lea     (%r13,%rdx,8), %r13     # A row base += nk*8
        dec     %rdi                    # one row done
        jnz     .Lrow_loop

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   gemm, .-gemm
        .section .note.GNU-stack,"",@progbits
