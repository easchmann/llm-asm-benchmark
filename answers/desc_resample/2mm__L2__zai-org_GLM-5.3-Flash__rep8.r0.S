# mm2.S
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D);
#
# Computes:  D = alpha * A * B * C + beta * D
#   A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj (row-major)
# tmp receives the intermediate product alpha * A * B.
#
# GNU assembler (AT&T syntax), x86-64 Linux, System V ABI.
# Uses SSE2 only (no calls, no AVX-512).
#
# Stack argument layout (System V):
#   ni -> rdi, nj -> rsi, nk -> rdx, nl -> rcx,
#   alpha -> xmm0, beta -> xmm1,
#   tmp -> r8, A -> r9, B/C/D -> stack slots.

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Fetch stack arguments (after 6 pushes: B=+56, C=+64, D=+72)
    mov  56(%rsp), %rbx              # B
    mov  64(%rsp), %r10              # C
    mov  72(%rsp), %r11              # D

    sub  $48, %rsp                   # local frame (16-byte aligned)
    movsd %xmm0,  0(%rsp)            # alpha
    movsd %xmm1,  8(%rsp)            # beta
    mov  %rbx, 16(%rsp)              # B base pointer
    mov  %r10, 24(%rsp)              # C base pointer
    mov  %r11, 32(%rsp)              # D base pointer
    #  40(%rsp): broadcast scratch (unused)

    mov  %rdi, %rbp                  # ni
    # %rsi = nj, %rdx = nk, %rcx = nl, %r8 = tmp, %r9 = A
    mov  16(%rsp), %r14              # r14 = B base (phase 1)

    # alphavec = [alpha, alpha]
    movsd 0(%rsp), %xmm7
    unpcklpd %xmm7, %xmm7

# ------------------------------------------------------------------
# Phase 1:  tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
# ------------------------------------------------------------------
    xor  %r15, %r15                  # i = 0
.Lp1_i:
    cmp  %rbp, %r15                  # i >= ni ?
    jge  .Lp1_done

    # rowT = tmp + i*nj
    mov  %r15, %rax
    imul %rsi, %rax
    lea  (%r8,%rax,1), %r10          # r10 = current tmp row
    # rowA = A + i*nk
    mov  %r15, %rax
    imul %rdx, %rax
    lea  (%r9,%rax,1), %rbx          # rbx = current A row

    # Zero the tmp row: rowT[j] = 0
    xorpd %xmm0, %xmm0
    xor  %r12, %r12
.Lp1_z:
    mov  %rsi, %rax
    sub  %r12, %rax
    cmp  $2, %rax
    jl   .Lp1_zt
    movdqu %xmm0, (%r10,%r12,8)
    add  $2, %r12
    jmp  .Lp1_z
.Lp1_zt:
    test %rax, %rax
    jz   .Lp1_zd
    movsd %xmm0, (%r10,%r12,8)
.Lp1_zd:

    # Accumulate over k: rowT[j] += A[i][k] * B[k][j]
    xor  %r13, %r13                  # k = 0
.Lp1_k:
    cmp  %rdx, %r13                  # k >= nk ?
    jge  .Lp1_ke

    # tvec = [A[i][k], A[i][k]]
    movsd (%rbx,%r13,8), %xmm2
    unpcklpd %xmm2, %xmm2

    # brow = B + k*nj
    mov  %r13, %rax
    imul %rsi, %rax
    lea  (%r14,%rax,1), %r11         # r11 = current B row

    xor  %r12, %r12                  # j = 0
.Lp1_j:
    mov  %rsi, %rax
    sub  %r12, %rax
    cmp  $2, %rax
    jl   .Lp1_jt
    movdqu (%r11,%r12,8), %xmm1      # B[k][j..j+1]
    movdqu (%r10,%r12,8), %xmm4      # rowT[j..j+1]
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm4
    movdqu %xmm4, (%r10,%r12,8)
    add  $2, %r12
    jmp  .Lp1_j
.Lp1_jt:
    test %rax, %rax
    jz   .Lp1_jd                     # even nj: no tail element
    movsd (%r11,%r12,8), %xmm1
    movsd (%r10,%r12,8), %xmm4
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm4
    movsd %xmm4, (%r10,%r12,8)
.Lp1_jd:
    inc  %r13
    jmp  .Lp1_k
.Lp1_ke:
    # Scale the finished row: rowT[j] *= alpha
    xor  %r12, %r12
.Lp1_a:
    mov  %rsi, %rax
    sub  %r12, %rax
    cmp  $2, %rax
    jl   .Lp1_at
    movdqu (%r10,%r12,8), %xmm1
    mulpd %xmm7, %xmm1
    movdqu %xmm1, (%r10,%r12,8)
    add  $2, %r12
    jmp  .Lp1_a
.Lp1_at:
    test %rax, %rax
    jz   .Lp1_ad
    movsd (%r10,%r12,8), %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm1, (%r10,%r12,8)
.Lp1_ad:
    inc  %r15
    jmp  .Lp1_i
.Lp1_done:

# ------------------------------------------------------------------
# Phase 2:  D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
# ------------------------------------------------------------------
    mov  24(%rsp), %r14              # r14 = C base
    mov  32(%rsp), %r9               # r9  = D base

    # betavec = [beta, beta]
    movsd 8(%rsp), %xmm5
    unpcklpd %xmm5, %xmm5

    xor  %r15, %r15                  # i = 0
.Lp2_i:
    cmp  %rbp, %r15                  # i >= ni ?
    jge  .Lp2_done

    # rowD = D + i*nl
    mov  %r15, %rax
    imul %rcx, %rax
    lea  (%r9,%rax,1), %r13          # r13 = current D row
    # rowT = tmp + i*nj
    mov  %r15, %rax
    imul %rsi, %rax
    lea  (%r8,%rax,1), %r10          # r10 = current tmp row

    # Scale D row by beta: rowD[l] *= beta
    xor  %r12, %r12
.Lp2_s:
    mov  %rcx, %rax
    sub  %r12, %rax
    cmp  $2, %rax
    jl   .Lp2_st
    movdqu (%r13,%r12,8), %xmm1
    mulpd %xmm5, %xmm1
    movdqu %xmm1, (%r13,%r12,8)
    add  $2, %r12
    jmp  .Lp2_s
.Lp2_st:
    test %rax, %rax
    jz   .Lp2_sd
    movsd (%r13,%r12,8), %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, (%r13,%r12,8)
.Lp2_sd:

    # Accumulate over j: rowD[l] += tmp[i][j] * C[j][l]
    xor  %r12, %r12                  # j = 0
.Lp2_j:
    cmp  %rsi, %r12                  # j >= nj ?
    jge  .Lp2_jend

    # cvec = [tmp[i][j], tmp[i][j]]
    movsd (%r10,%r12,8), %xmm3
    unpcklpd %xmm3, %xmm3

    # crow = C + j*nl
    mov  %r12, %rax
    imul %rcx, %rax
    lea  (%r14,%rax,1), %r11         # r11 = current C row

    xor  %rdx, %rdx                  # l = 0
.Lp2_l:
    mov  %rcx, %rax
    sub  %rdx, %rax
    cmp  $2, %rax
    jl   .Lp2_lt
    movdqu (%r11,%rdx,8), %xmm1      # C[j][l..l+1]
    movdqu (%r13,%rdx,8), %xmm4      # rowD[l..l+1]
    mulpd %xmm3, %xmm1
    addpd %xmm1, %xmm4
    movdqu %xmm4, (%r13,%rdx,8)
    add  $2, %rdx
    jmp  .Lp2_l
.Lp2_lt:
    test %rax, %rax
    jz   .Lp2_ld                     # even nl: no tail element
    movsd (%r11,%rdx,8), %xmm1
    movsd (%r13,%rdx,8), %xmm4
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm4
    movsd %xmm4, (%r13,%rdx,8)
.Lp2_ld:
    inc  %r12
    jmp  .Lp2_j
.Lp2_jend:
    inc  %r15
    jmp  .Lp2_i
.Lp2_done:

    add  $48, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
.Lend_mm2:
    .size mm2, .Lend_mm2 - mm2
