# -----------------------------------------------------------------------------
# mm2 -- compute D = alpha*A*B*C + beta*D
#
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Layout (row-major):
#   A: ni x nk   B: nk x nj   C: nj x nl   D: ni x nl   tmp: ni x nj
#
# Algorithm (PolyBench-style 2MM, two passes over rows):
#   pass 1: for each i:  tmp_row = 0
#                        for k:  tmp_row += (alpha*A[i][k]) * B[k][:]
#   pass 2: for each i:  D_row   *= beta
#                        for k:  D_row   += tmp[i][k] * C[k][:]
#
# All inner loops are 4-wide vectorised with AVX plus a scalar tail loop;
# every loop is a guarded count-up loop, so arbitrary runtime sizes work.
#
# System V AMD64 argument mapping:
#   ni -> rdi   nj -> rsi   nk -> rdx   nl -> rcx
#   alpha -> xmm0          beta -> xmm1
#   tmp -> r8   A -> r9    B -> 16(rbp)   C -> 24(rbp)   D -> 32(rbp)
#
# Register usage:
#   r14 = ni  r15 = nj  rbx = nk (pass1) / D base (pass2)  r12 = nl
#   r8 = tmp base  r9 = A base  r11 = B base (pass1) / C base (pass2)
#   r13 = i, r10 = tmp row, rdi = A row (pass1) / C row (pass2)
#   rsi, rdx, rcx, rax = pointers/counters
#   ymm0 = alpha/beta broadcast, ymm1 = broadcast scalar, ymm2/ymm3 = temps
#   stack locals: -8 alpha, -16 beta, -32 (nj&~3), -40 (nl&~3)
# -----------------------------------------------------------------------------

    .text
    .p2align 4
    .globl  mm2
    .type   mm2, @function

mm2:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $56, %rsp

    # stash the values needed across both passes
    mov     %rdi, %r14              # ni
    mov     %rsi, %r15              # nj
    mov     %rdx, %rbx              # nk
    mov     %rcx, %r12              # nl
    vmovsd  %xmm0, -8(%rbp)         # alpha
    vmovsd  %xmm1, -16(%rbp)        # beta

    # vecj = nj & ~3 : doubles covered by the 4-wide vector loop of a tmp row
    mov     %r15, %rax
    and     $-4, %rax
    movq    %rax, -32(%rbp)

    mov     16(%rbp), %r11          # r11 = B base

    # ==================== pass 1: tmp = alpha * A*B ====================
    vbroadcastsd -8(%rbp), %ymm0    # ymm0 = alpha broadcast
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
    cmpq    -32(%rbp), %rcx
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
    mov     %rdi, %rsi              # rsi = &A[i][k]
    mov     %r11, %rdx              # rdx = B row k
    xor     %eax, %eax              # k = 0
.Lpass1_k:
    cmp     %rbx, %rax
    jae     .Lpass1_k_end

    vbroadcastsd (%rsi), %ymm1      # ymm1 = A[i][k]
    vmulpd  %ymm0, %ymm1, %ymm1     #       * alpha

    xor     %ecx, %ecx              # j = 0
.Lacc1_vec:
    cmpq    -32(%rbp), %rcx
    jae     .Lacc1_tail
    vmovupd (%rdx,%rcx,8), %ymm2    # B[k][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2     # a*B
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
    lea     (%rdi,%rbx,8), %rdi     # next A row
    inc     %r13
    jmp     .Lpass1_i
.Lpass1_i_end:

    # ==================== pass 2: D = beta*D + tmp*C ====================
    mov     %r12, %rax
    and     $-4, %rax
    movq    %rax, -40(%rbp)         # vecl = nl & ~3

    mov     24(%rbp), %r11          # r11 = C base
    mov     32(%rbp), %rbx          # rbx = D base

    vbroadcastsd -16(%rbp), %ymm0   # ymm0 = beta broadcast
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

    # D_row *= beta
    xor     %ecx, %ecx
.Lscale_vec:
    cmpq    -40(%rbp), %rcx
    jae     .Lscale_tail
    vmovupd (%rdx,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)
    add     $4, %rcx
    jmp     .Lscale_vec
.Lscale_tail:
    cmp     %r12, %rcx
    jae     .Lscale_done
    vmovsd  (%rdx,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rcx,8)
    inc     %rcx
    jmp     .Lscale_tail
.Lscale_done:

    # for k: D_row += broadcast(tmp[i][k]) * C_row[k]
    mov     %r10, %rsi              # rsi = &tmp[i][k]
    mov     %r11, %rdi              # rdi = C row k
    xor     %eax, %eax              # k = 0
.Lpass2_k:
    cmp     %r15, %rax
    jae     .Lpass2_k_end

    vbroadcastsd (%rsi), %ymm1      # ymm1 = tmp[i][k]

    xor     %ecx, %ecx              # j = 0
.Lacc2_vec:
    cmpq    -40(%rbp), %rcx
    jae     .Lacc2_tail
    vmovupd (%rdi,%rcx,8), %ymm2    # C[k][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2     # t*C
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
    add     $56, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mm2, .-mm2
