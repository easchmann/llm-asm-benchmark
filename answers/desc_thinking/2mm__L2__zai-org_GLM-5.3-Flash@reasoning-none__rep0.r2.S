# -----------------------------------------------------------------------------
# mm2 -- D = alpha*A*B*C + beta*D   (PolyBench-style 2MM)
#
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Layout (row-major):
#   A: ni x nk   B: nk x nj   C: nj x nl   D: ni x nl   tmp: ni x nj
#
# Algorithm (two passes, row-wise AXPY form):
#   pass 1: for each i:  tmp_row = 0
#                        for k:  tmp_row += (alpha*A[i][k]) * B[k][:]
#   pass 2: for each i:  D_row   *= beta
#                        for k:  D_row   += tmp[i][k] * C[k][:]
#
# Inner loops are 4-wide vectorised with AVX, with scalar tail loops; all
# loops are guarded count-up loops, so arbitrary runtime sizes work.
#
# System V AMD64 argument mapping (11 args):
#   ni -> rdi   nj -> rsi   nk -> rdx   nl -> rcx
#   alpha -> xmm0          beta -> xmm1
#   tmp -> r8   A -> r9    B, C, D -> first three stack slots
#
# IMPORTANT: alpha and beta are broadcast into ymm0 / ymm4 immediately on
# entry.  Pass 1 uses ymm1..ymm3 as scratch, which destroys xmm1 (beta);
# saving beta in ymm4 up front (no other code touches ymm4) keeps the
# correct scaling factor for pass 2.
#
# Register assignment:
#   r14 = ni   r15 = nj   r12 = nl
#   rbx = nk (pass 1) / D base (pass 2)
#   rbp = nj&~3 (pass 1) / nl&~3 (pass 2)  -> vector-loop bound
#   r8  = tmp base, r9 = A base
#   r11 = B base (pass 1) / C base (pass 2)
#   ymm0 = alpha, ymm4 = beta,  ymm1..ymm3 = scratch
#   r13 = i, r10 = tmp row, rdi = A row (pass 1) / C row (pass 2)
#   rsi, rdx, rcx, rax = inner pointers/counters (caller-saved)
#
# Stack arg offsets after the six pushes below (entry rsp + 48):
#   B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
# -----------------------------------------------------------------------------

    .text
    .p2align 4
    .globl  mm2
    .type   mm2, @function

mm2:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # stash the runtime sizes
    mov     %rdi, %r14              # r14 = ni
    mov     %rsi, %r15              # r15 = nj
    mov     %rdx, %rbx              # rbx = nk
    mov     %rcx, %r12              # r12 = nl
    # r8 = tmp base, r9 = A base (already in place)

    # Broadcast the scalars BEFORE the argument xmm registers can be
    # clobbered by scratch use in the loops.
    vbroadcastsd %xmm0, %ymm0       # ymm0 = alpha in all lanes
    vbroadcastsd %xmm1, %ymm4       # ymm4 = beta, kept across pass 1

    # ==================== pass 1: tmp = alpha * A*B ====================
    mov     %r15, %rbp
    and     $-4, %rbp               # rbp = nj & ~3 (4-wide vector bound)

    mov     56(%rsp), %r11          # r11 = B base (stack arg)

    mov     %r8,  %r10              # r10 = current tmp row
    mov     %r9,  %rdi              # rdi = current A row
    xor     %r13, %r13              # i = 0
.Lpass1_i:
    cmp     %r14, %r13
    jae     .Lpass1_i_end

    # tmp[i][0 .. nj-1] = 0.0
    vxorpd  %ymm2, %ymm2, %ymm2
    xor     %ecx, %ecx
.Lzero_vec:
    cmp     %rbp, %rcx
    jae     .Lzero_tail
    vmovupd %ymm2, (%r10,%rcx,8)
    add     $4, %rcx
    jmp     .Lzero_vec
.Lzero_tail:
    cmp     %r15, %rcx
    jae     .Lzero_done
    vmovsd  %xmm2, (%r10,%rcx,8)
    inc     %rcx
    jmp     .Lzero_tail
.Lzero_done:

    # for k: tmp_row += broadcast(alpha * A[i][k]) * B_row[k]
    mov     %rdi, %rsi              # rsi walks &A[i][0..nk-1]
    mov     %r11, %rdx              # rdx = B row k (restart at B base)
    xor     %eax, %eax              # k = 0
.Lpass1_k:
    cmp     %rbx, %rax
    jae     .Lpass1_k_end

    vbroadcastsd (%rsi), %ymm1      # ymm1 = A[i][k]
    vmulpd  %ymm0, %ymm1, %ymm1     #       * alpha

    xor     %ecx, %ecx              # j = 0
.Lacc1_vec:
    cmp     %rbp, %rcx
    jae     .Lacc1_tail
    vmovupd (%rdx,%rcx,8), %ymm2    # B[k][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2     # alpha*A*B
    vmovupd (%r10,%rcx,8), %ymm3    # tmp[i][j..j+3]
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r10,%rcx,8)
    add     $4, %rcx
    jmp     .Lacc1_vec
.Lacc1_tail:
    cmp     %r15, %rcx
    jae     .Lacc1_done
    vmovsd  (%rdx,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r10,%rcx,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%rcx,8)
    inc     %rcx
    jmp     .Lacc1_tail
.Lacc1_done:

    add     $8, %rsi                # next A element
    lea     (%rdx,%r15,8), %rdx     # next B row (+= nj doubles)
    inc     %rax
    jmp     .Lpass1_k
.Lpass1_k_end:

    lea     (%r10,%r15,8), %r10     # next tmp row
    lea     (%rdi,%rbx,8), %rdi     # next A row (+= nk doubles)
    inc     %r13
    jmp     .Lpass1_i
.Lpass1_i_end:

    # ==================== pass 2: D = beta*D + tmp*C ====================
    mov     %r12, %rbp
    and     $-4, %rbp               # rbp = nl & ~3 (4-wide vector bound)

    mov     64(%rsp), %r11          # r11 = C base (stack arg)
    mov     72(%rsp), %rbx          # rbx = D base (stack arg)

    xor     %r13, %r13              # i = 0
.Lpass2_i:
    cmp     %r14, %r13
    jae     .Lpass2_i_end

    mov     %r13, %rax
    imul    %r15, %rax
    lea     (%r8,%rax,8), %r10      # r10 = tmp row i
    mov     %r13, %rax
    imul    %r12, %rax
    lea     (%rbx,%rax,8), %rdx     # rdx = D row i

    # D_row *= beta   (beta lives in ymm4 / xmm4 low lane)
    xor     %ecx, %ecx
.Lscale_vec:
    cmp     %rbp, %rcx
    jae     .Lscale_tail
    vmovupd (%rdx,%rcx,8), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)
    add     $4, %rcx
    jmp     .Lscale_vec
.Lscale_tail:
    cmp     %r12, %rcx
    jae     .Lscale_done
    vmovsd  (%rdx,%rcx,8), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rcx,8)
    inc     %rcx
    jmp     .Lscale_tail
.Lscale_done:

    # for k: D_row += broadcast(tmp[i][k]) * C_row[k]
    mov     %r10, %rsi              # rsi walks &tmp[i][0..nj-1]
    mov     %r11, %rdi              # rdi = C row k (restart at C base)
    xor     %eax, %eax              # k = 0
.Lpass2_k:
    cmp     %r15, %rax
    jae     .Lpass2_k_end

    vbroadcastsd (%rsi), %ymm1      # ymm1 = tmp[i][k]

    xor     %ecx, %ecx              # j = 0
.Lacc2_vec:
    cmp     %rbp, %rcx
    jae     .Lacc2_tail
    vmovupd (%rdi,%rcx,8), %ymm2    # C[k][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2     # tmp*C
    vmovupd (%rdx,%rcx,8), %ymm3    # D[i][j..j+3]
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%rcx,8)
    add     $4, %rcx
    jmp     .Lacc2_vec
.Lacc2_tail:
    cmp     %r12, %rcx
    jae     .Lacc2_done
    vmovsd  (%rdi,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rdx,%rcx,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx,%rcx,8)
    inc     %rcx
    jmp     .Lacc2_tail
.Lacc2_done:

    add     $8, %rsi                # next tmp element
    lea     (%rdi,%r12,8), %rdi     # next C row (+= nl doubles)
    inc     %rax
    jmp     .Lpass2_k
.Lpass2_k_end:

    inc     %r13
    jmp     .Lpass2_i
.Lpass2_i_end:

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
