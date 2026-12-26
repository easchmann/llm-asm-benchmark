# mm2: tmp = alpha * (A*B); D = beta*D + tmp*C
#
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# SysV AMD64 ABI argument placement on entry:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = tmp, r9 = A
#   8(%rsp)  = B
#   16(%rsp) = C
#   24(%rsp) = D
#   xmm0 = alpha, xmm1 = beta
#
# Final register map (after prologue):
#   r12 = ni   r13 = nj   r14 = nk   r15 = nl
#   rbx = tmp  rbp = A    r8  = B    r9  = C    r10 = D
#   xmm14 = alpha   xmm15 = beta
#   scratch: rax, rcx, rdx, rsi, rdi, r11, xmm0-xmm13

    .text
    .globl mm2
    .type mm2, @function
mm2:
    # stash alpha/beta
    movsd   %xmm0, %xmm14
    movsd   %xmm1, %xmm15

    # read stack args first (before pushing changes rsp), save into
    # registers that are not yet otherwise needed (rax, r11) plus one
    # more; we delay reading D's slot until after nk is copied out of rdx.
    mov     8(%rsp), %rax          # B  -> rax (temp)
    mov     16(%rsp), %r11         # C  -> r11 (temp)

    # now move the register-passed args into their persistent homes
    mov     %rdi, %r12              # ni
    mov     %rsi, %r13              # nj
    mov     %rdx, %r14              # nk   (rdx now free)
    mov     %rcx, %r15              # nl   (rcx now free)
    mov     %r8,  %rbx              # tmp
    mov     %r9,  %rbp              # A

    mov     24(%rsp), %rdx          # D -> rdx (temp; rdx is free now)

    # move B, C, D into their final persistent registers
    mov     %rax, %r8               # B
    mov     %r11, %r9               # C
    mov     %rdx, %r10              # D

    # save callee-saved registers we use
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # ---------------------------------------------------------------
    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
    # ---------------------------------------------------------------
    xor     %rsi, %rsi              # i = 0
.L1_i:
    cmp     %r12, %rsi
    jge     .L1_i_done

    xor     %rdi, %rdi              # j = 0
.L1_j:
    cmp     %r13, %rdi
    jge     .L1_j_done

    xorpd   %xmm0, %xmm0            # sum = 0
    xor     %rax, %rax              # k = 0
.L1_k:
    cmp     %r14, %rax
    jge     .L1_k_done

    mov     %rsi, %rcx
    imul    %r14, %rcx              # i*nk
    add     %rax, %rcx              # i*nk+k
    lea     (%rbp,%rcx,8), %rdx     # &A[i][k]
    movsd   (%rdx), %xmm1

    mov     %rax, %rcx
    imul    %r13, %rcx              # k*nj
    add     %rdi, %rcx              # k*nj+j
    lea     (%r8,%rcx,8), %rdx      # &B[k][j]
    movsd   (%rdx), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %rax
    jmp     .L1_k
.L1_k_done:
    mulsd   %xmm14, %xmm0           # sum *= alpha

    mov     %rsi, %rcx
    imul    %r13, %rcx              # i*nj
    add     %rdi, %rcx              # i*nj+j
    lea     (%rbx,%rcx,8), %rdx     # &tmp[i][j]
    movsd   %xmm0, (%rdx)

    inc     %rdi
    jmp     .L1_j
.L1_j_done:
    inc     %rsi
    jmp     .L1_i
.L1_i_done:

    # ---------------------------------------------------------------
    # Phase 2: D[i][l] = beta*D[i][l] + sum_j tmp[i][j]*C[j][l]
    # ---------------------------------------------------------------
    xor     %rsi, %rsi              # i = 0
.L2_i:
    cmp     %r12, %rsi
    jge     .L2_i_done

    # scale row i of D by beta
    xor     %rdi, %rdi              # l = 0
.L2_scale_l:
    cmp     %r15, %rdi
    jge     .L2_scale_done

    mov     %rsi, %rcx
    imul    %r15, %rcx              # i*nl
    add     %rdi, %rcx              # i*nl+l
    lea     (%r10,%rcx,8), %rdx     # &D[i][l]
    movsd   (%rdx), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rdx)

    inc     %rdi
    jmp     .L2_scale_l
.L2_scale_done:

    # accumulate tmp[i][j]*C[j][l] into D[i][l]
    xor     %rdi, %rdi              # j = 0
.L2_j:
    cmp     %r13, %rdi
    jge     .L2_j_done

    mov     %rsi, %rcx
    imul    %r13, %rcx              # i*nj
    add     %rdi, %rcx              # i*nj+j
    lea     (%rbx,%rcx,8), %rdx     # &tmp[i][j]
    movsd   (%rdx), %xmm1           # t = tmp[i][j]

    xor     %rax, %rax              # l = 0
.L2_l:
    cmp     %r15, %rax
    jge     .L2_l_done

    mov     %rdi, %rcx
    imul    %r15, %rcx              # j*nl
    add     %rax, %rcx              # j*nl+l
    lea     (%r9,%rcx,8), %rdx      # &C[j][l]
    movsd   (%rdx), %xmm2
    mulsd   %xmm1, %xmm2            # t * C[j][l]

    mov     %rsi, %rcx
    imul    %r15, %rcx              # i*nl
    add     %rax, %rcx              # i*nl+l
    lea     (%r10,%rcx,8), %rdx     # &D[i][l]
    movsd   (%rdx), %xmm0
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%rdx)

    inc     %rax
    jmp     .L2_l
.L2_l_done:
    inc     %rdi
    jmp     .L2_j
.L2_j_done:
    inc     %rsi
    jmp     .L2_i
.L2_i_done:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size mm2, .-mm2
