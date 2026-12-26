# call-id: 984505
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Computes:  tmp = alpha * (A*B);   D = beta*D + tmp*C
#   A : ni x nk,  B : nk x nj,  C : nj x nl,  D : ni x nl,  tmp : ni x nj
#   all row-major, doubles.  D is updated in place.

    .text
    .globl mm2
mm2:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $48, %rsp

    # Local frame (offsets from %rsp):
    #   +0  : nj          +8  : nk        +16 : nl
    #   +24 : alpha       +32 : beta      +40 : ni
    # Stack arguments (entry: ret at 0(%rsp), B,C,D at 8,16,24;
    # after 6 pushes (48) and sub 48 -> total shift 96):
    #   104(%rsp) : B     112(%rsp) : C   120(%rsp) : D

    mov  %r8, %r12                  # r12 = tmp base
    mov  %r9, %r13                  # r13 = A base
    mov  104(%rsp), %r14            # r14 = B base
    mov  112(%rsp), %r15            # r15 = C base
    mov  120(%rsp), %rbp            # rbp = D base

    vmovsd %xmm0, 24(%rsp)          # save alpha
    vmovsd %xmm1, 32(%rsp)          # save beta
    mov  %rsi, (%rsp)               # nj
    mov  %rdx, 8(%rsp)              # nk
    mov  %rcx, 16(%rsp)             # nl
    mov  %rdi, 40(%rsp)             # ni

    vxorps %ymm5, %ymm5, %ymm5      # zero vector for clearing tmp rows
    vxorps %xmm6, %xmm6, %xmm6      # zero scalar for tails

    # ----------------------------------------------------------------
    # Part 1:  tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # ----------------------------------------------------------------
    mov  (%rsp), %rbx               # rbx = nj*8 (row stride of tmp and B)
    shl  $3, %rbx

    mov  %r12, %r10                 # r10 = tmp row base
    mov  %r13, %r11                 # r11 = A row base
    mov  40(%rsp), %rdi             # i = ni
    test %rdi, %rdi
    jz   .Lp1_done

.Li1_loop:
    # ---- zero the tmp row (nj doubles) ----
    mov  %r10, %rsi
    mov  (%rsp), %r8                # nj
    mov  %r8, %rcx
    shr  $2, %r8
    test %r8, %r8
    jz   .Lp1z_rem
.Lp1z_vec:
    vmovupd %ymm5, (%rsi)
    add  $32, %rsi
    dec  %r8
    jnz  .Lp1z_vec
.Lp1z_rem:
    and  $3, %rcx
    jz   .Lp1z_done
.Lp1z_scl:
    vmovsd %xmm6, (%rsi)
    add  $8, %rsi
    dec  %rcx
    jnz  .Lp1z_scl
.Lp1z_done:

    # ---- accumulate over k: tmp_row += A[i][k] * B[k][:] ----
    mov  8(%rsp), %rcx              # nk
    test %rcx, %rcx
    jz   .Lp1_scale
    mov  %r11, %rsi                 # rsi = &A[i][k]
    mov  %r14, %rdx                 # rdx = &B[k][0]
.Lp1_k:
    vbroadcastsd (%rsi), %ymm4      # ymm4 = A[i][k]
    add  $8, %rsi

    # NOTE: the vector + scalar loops below advance rdx through the
    # entire B row, so at the end rdx already points at B[k+1][0].
    # (The previous version added the row stride again here, which
    # skipped a B row every k step -- the bug.)

    mov  (%rsp), %r8                # nj
    shr  $2, %r8
    mov  %r10, %r9                  # r9 = &tmp[i][0]
    test %r8, %r8
    jz   .Lp1_k_rem
.Lp1_jv:
    vmovupd (%rdx), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd (%r9), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9)
    add  $32, %rdx
    add  $32, %r9
    dec  %r8
    jnz  .Lp1_jv
.Lp1_k_rem:
    mov  (%rsp), %r8
    and  $3, %r8
    jz   .Lp1_k_next
.Lp1_js:
    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  (%r9), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)
    add  $8, %rdx
    add  $8, %r9
    dec  %r8
    jnz  .Lp1_js
.Lp1_k_next:
    dec  %rcx
    jnz  .Lp1_k

    # ---- scale tmp row by alpha ----
.Lp1_scale:
    vbroadcastsd 24(%rsp), %ymm4    # ymm4 = alpha
    mov  (%rsp), %rcx               # nj
    mov  %rcx, %r8
    shr  $2, %r8
    mov  %r10, %r9
    test %r8, %r8                   # GUARD: skip vector loop if nj < 4
    jz   .Lp1s_rem
.Lp1s_vec:
    vmovupd (%r9), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    add  $32, %r9
    dec  %r8
    jnz  .Lp1s_vec
.Lp1s_rem:
    mov  (%rsp), %r8
    and  $3, %r8
    jz   .Lp1s_done
.Lp1s_scl:
    vmovsd  (%r9), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    add  $8, %r9
    dec  %r8
    jnz  .Lp1s_scl
.Lp1s_done:
    add  %rbx, %r10                 # next tmp row (nj*8)
    mov  8(%rsp), %rax              # nk
    shl  $3, %rax
    add  %rax, %r11                 # next A row
    dec  %rdi
    jnz  .Li1_loop

.Lp1_done:
    # ----------------------------------------------------------------
    # Part 2:  D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]
    # ----------------------------------------------------------------
    vbroadcastsd 32(%rsp), %ymm5    # ymm5 = beta
    mov  16(%rsp), %rbx             # rbx = nl*8 (row stride of C and D)
    shl  $3, %rbx
    mov  %r12, %r10                 # r10 = tmp row base
    mov  %r15, %r11                 # r11 = C base (row 0)
    mov  40(%rsp), %rdi             # i = ni
    test %rdi, %rdi
    jz   .Lp2_done

.Li2_loop:
    # ---- scale D row by beta ----
    mov  %rbp, %r9                  # r9 = &D[i][0]
    mov  16(%rsp), %r8              # nl
    mov  %r8, %rcx
    shr  $2, %r8
    test %r8, %r8
    jz   .Lp2b_rem
.Lp2b_vec:
    vmovupd (%r9), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    add  $32, %r9
    dec  %r8
    jnz  .Lp2b_vec
.Lp2b_rem:
    and  $3, %rcx
    jz   .Lp2b_done
.Lp2b_scl:
    vmovsd  (%r9), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    add  $8, %r9
    dec  %rcx
    jnz  .Lp2b_scl
.Lp2b_done:

    # ---- accumulate over j: D_row += tmp[i][j] * C[j][:] ----
    mov  %r10, %rsi                 # rsi = &tmp[i][0]
    mov  %r11, %rdx                 # rdx = &C[0][0]
    mov  (%rsp), %rcx               # nj
    test %rcx, %rcx
    jz   .Li2_next
.Lp2_j:
    vbroadcastsd (%rsi), %ymm4      # ymm4 = tmp[i][j]
    add  $8, %rsi

    # NOTE: as in Part 1, the loops below advance rdx through the
    # whole C row, leaving rdx at C[j+1][0] afterwards.

    mov  16(%rsp), %r8              # nl
    shr  $2, %r8
    mov  %rbp, %r9                  # r9 = &D[i][0]
    test %r8, %r8
    jz   .Lp2_l_rem
.Lp2_lv:
    vmovupd (%rdx), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd (%r9), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9)
    add  $32, %rdx
    add  $32, %r9
    dec  %r8
    jnz  .Lp2_lv
.Lp2_l_rem:
    mov  16(%rsp), %r8
    and  $3, %r8
    jz   .Lp2_l_next
.Lp2_ls:
    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  (%r9), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)
    add  $8, %rdx
    add  $8, %r9
    dec  %r8
    jnz  .Lp2_ls
.Lp2_l_next:
    dec  %rcx
    jnz  .Lp2_j

.Li2_next:
    mov  (%rsp), %rax               # nj
    shl  $3, %rax
    add  %rax, %r10                 # next tmp row (nj*8)
    add  %rbx, %rbp                 # next D row (nl*8)
    dec  %rdi
    jnz  .Li2_loop

.Lp2_done:
    vzeroupper
    add  $48, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
