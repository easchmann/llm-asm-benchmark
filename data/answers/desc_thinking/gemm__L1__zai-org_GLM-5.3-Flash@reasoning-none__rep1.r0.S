# =============================================================================
# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
#
#   C <- beta*C + alpha*A*B   (row-major)
#
# System V AMD64 args:
#   ni -> %rdi   nj -> %rsi   nk -> %rdx   alpha -> %xmm0   beta -> %xmm1
#   C  -> %rcx   A  -> %r8    B  -> %r9
#
# For every row of C the row is first scaled by beta, then for k = 0..nk-1
# the vector alpha*A[i][k]*B[k][j] is added to every column j -- exactly the
# operation order of the reference loop, so each element is accumulated
# sequentially over k.
#
# Structure: the row is processed in 32-column blocks whose eight 4-double
# ymm accumulators (ymm8-ymm15) stay in registers for the whole k loop;
# the remaining (nj & 31) columns are updated per k with 8/4/2/1-wide ops.
#
# Only SSE2/AVX instructions are used (no FMA3, no AVX-512).
# =============================================================================
        .text
        .p2align 4
        .globl gemm
        .type gemm, @function
gemm:
        push %rbp
        push %rbx
        push %r12
        push %r13
        push %r14
        push %r15
        sub $24, %rsp

        # stash scalars and build broadcast vectors
        vmovsd %xmm0, (%rsp)            # alpha
        vmovsd %xmm1, 8(%rsp)           # beta
        vbroadcastsd (%rsp), %ymm6      # ymm6 = alpha in all lanes
        vbroadcastsd 8(%rsp), %ymm1     # ymm1 = beta  in all lanes

        mov %rdi, %r12                  # r12 = rows remaining
        mov %rsi, %rbx                  # rbx = nj
        mov %rdx, %rbp                  # rbp = nk
        mov %rcx, %r13                  # r13 = current C row
        mov %r8,  %r14                  # r14 = current A row
        mov %r9,  %r15                  # r15 = B base

.Lrow:
        # ---------------- phase 1: C_row *= beta ----------------
        mov %r13, %r8
        mov %rbx, %rcx
        shr $4, %rcx                    # full 16-double blocks
        jz .Lp1_mid
.Lp1_16:
        vmulpd 0(%r8), %ymm1, %ymm2
        vmulpd 32(%r8), %ymm1, %ymm3
        vmulpd 64(%r8), %ymm1, %ymm4
        vmulpd 96(%r8), %ymm1, %ymm5
        vmovupd %ymm2, 0(%r8)
        vmovupd %ymm3, 32(%r8)
        vmovupd %ymm4, 64(%r8)
        vmovupd %ymm5, 96(%r8)
        add $128, %r8
        dec %rcx
        jnz .Lp1_16
.Lp1_mid:
        mov %rbx, %rcx
        and $15, %rcx                   # columns left (0..15)
.Lp1_4:
        cmp $4, %rcx
        jb .Lp1_2
        vmulpd (%r8), %ymm1, %ymm2
        vmovupd %ymm2, (%r8)
        add $32, %r8
        sub $4, %rcx
        jmp .Lp1_4
.Lp1_2:
        cmp $2, %rcx
        jb .Lp1_1
        vmulpd (%r8), %xmm1, %xmm2
        vmovupd %xmm2, (%r8)
        add $16, %r8
        sub $2, %rcx
        jmp .Lp1_2
.Lp1_1:
        test %rcx, %rcx
        jz .Lp1_done
        vmulsd (%r8), %xmm1, %xmm2
        vmovsd %xmm2, (%r8)
.Lp1_done:

        # -------- phase 2: row += alpha*A[i][k]*B[k][:], k = 0..nk-1 --------
        mov %r13, %rdi                  # rdi walks the C row columns
        mov %r14, %r9                   # r9  walks A[i][k]
        mov %rbx, %r10
        shl $3, %r10                    # r10 = 8*nj = B row stride (bytes)
        mov %rbx, %rcx
        shr $5, %rcx                    # number of 32-column groups
        jz .Lp2_tail

.Lgrp:
        # load this C block (already scaled by beta) into accumulators
        vmovupd 0(%rdi), %ymm8
        vmovupd 32(%rdi), %ymm9
        vmovupd 64(%rdi), %ymm10
        vmovupd 96(%rdi), %ymm11
        vmovupd 128(%rdi), %ymm12
        vmovupd 160(%rdi), %ymm13
        vmovupd 192(%rdi), %ymm14
        vmovupd 224(%rdi), %ymm15
        mov %r15, %r11                  # r11 = matching B pointer
        add %rdi, %r11
        sub %r13, %r11
        mov %rbp, %rdx                  # k counter
.Lgk:
        vbroadcastsd (%r9), %ymm7       # broadcast A[i][k]
        add $8, %r9
        vmulpd %ymm6, %ymm7, %ymm7      # ymm7 = alpha*A[i][k] in all lanes
        vmulpd 0(%r11), %ymm7, %ymm0
        vaddpd %ymm0, %ymm8, %ymm8
        vmulpd 32(%r11), %ymm7, %ymm0
        vaddpd %ymm0, %ymm9, %ymm9
        vmulpd 64(%r11), %ymm7, %ymm0
        vaddpd %ymm0, %ymm10, %ymm10
        vmulpd 96(%r11), %ymm7, %ymm0
        vaddpd %ymm0, %ymm11, %ymm11
        vmulpd 128(%r11), %ymm7, %ymm0
        vaddpd %ymm0, %ymm12, %ymm12
        vmulpd 160(%r11), %ymm7, %ymm0
        vaddpd %ymm0, %ymm13, %ymm13
        vmulpd 192(%r11), %ymm7, %ymm0
        vaddpd %ymm0, %ymm14, %ymm14
        vmulpd 224(%r11), %ymm7, %ymm0
        vaddpd %ymm0, %ymm15, %ymm15
        prefetcht0 (%r11,%r10,2)        # hint: B row k+2
        add %r10, %r11                  # next row of B
        dec %rdx
        jnz .Lgk
        vmovupd %ymm8, 0(%rdi)
        vmovupd %ymm9, 32(%rdi)
        vmovupd %ymm10, 64(%rdi)
        vmovupd %ymm11, 96(%rdi)
        vmovupd %ymm12, 128(%rdi)
        vmovupd %ymm13, 160(%rdi)
        vmovupd %ymm14, 192(%rdi)
        vmovupd %ymm15, 224(%rdi)
        add $256, %rdi
        dec %rcx
        jnz .Lgrp

.Lp2_tail:                              # leftover columns (nj & 31)
        mov %rbx, %rdx
        and $31, %rdx
        jz .Lp2_done
        mov %r14, %r9                   # A walker restarts at row base
        mov %rdi, %r11
        sub %r13, %r11
        add %r15, %r11                  # r11 = B + first leftover column offset
        mov %rbp, %rcx                  # k counter
.Llk:
        vbroadcastsd (%r9), %ymm7
        add $8, %r9
        vmulpd %ymm6, %ymm7, %ymm7
        mov %rdi, %rax                  # C walker
        mov %r11, %rsi                  # B walker
        mov %rbx, %rdx
        and $31, %rdx                   # columns for this k
.Llk8:
        cmp $8, %rdx
        jb .Llk4
        vmovupd (%rax), %ymm0
        vmulpd (%rsi), %ymm7, %ymm2
        vaddpd %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        vmovupd 32(%rax), %ymm3
        vmulpd 32(%rsi), %ymm7, %ymm4
        vaddpd %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, 32(%rax)
        add $64, %rax
        add $64, %rsi
        sub $8, %rdx
        jmp .Llk8
.Llk4:
        cmp $4, %rdx
        jb .Llk2
        vmovupd (%rax), %ymm0
        vmulpd (%rsi), %ymm7, %ymm2
        vaddpd %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        add $32, %rax
        add $32, %rsi
        sub $4, %rdx
        jmp .Llk4
.Llk2:
        cmp $2, %rdx
        jb .Llk1
        vmovupd (%rax), %xmm0
        vmulpd (%rsi), %xmm7, %xmm2
        vaddpd %xmm2, %xmm0, %xmm0
        vmovupd %xmm0, (%rax)
        add $16, %rax
        add $16, %rsi
        sub $2, %rdx
        jmp .Llk2
.Llk1:
        test %rdx, %rdx
        jz .Llk_end
        vmulsd (%rsi), %xmm7, %xmm2
        vmovsd (%rax), %xmm0
        vaddsd %xmm2, %xmm0, %xmm0
        vmovsd %xmm0, (%rax)
.Llk_end:
        add %r10, %r11                  # next row of B
        dec %rcx
        jnz .Llk

.Lp2_done:
        add %r10, %r13                  # advance to next C row
        lea (%r14,%rbp,8), %r14         # advance to next A row
        dec %r12
        jnz .Lrow

        vzeroupper
        add $24, %rsp
        pop %r15
        pop %r14
        pop %r13
        pop %r12
        pop %rbx
        pop %rbp
        ret
        .size gemm, .-gemm

        .section .note.GNU-stack,"",@note
