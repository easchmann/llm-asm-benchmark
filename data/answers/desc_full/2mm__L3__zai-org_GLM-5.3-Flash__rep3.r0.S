# call-id: 989357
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
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 48

    # Local frame (offsets from rsp):
    #   +0  : nj          +8  : nk         +16 : nl
    #   +24 : alpha       +32 : beta       +40 : ni
    # Stack arguments (entry: ret at +0, then B,C,D at +8,+16,+24;
    # after 6 pushes (48) and sub 48 -> total shift 96):
    #   +104 : B          +112 : C         +120 : D

    mov  r12, r8                  # r12 = tmp base
    mov  r13, r9                  # r13 = A base
    mov  r14, [rsp+104]           # r14 = B base
    mov  r15, [rsp+112]           # r15 = C base
    mov  rbp, [rsp+120]           # rbp = D base

    vmovsd [rsp+24], xmm0         # save alpha
    vmovsd [rsp+32], xmm1         # save beta
    mov  [rsp], rsi               # nj
    mov  [rsp+8], rdx             # nk
    mov  [rsp+16], rcx            # nl
    mov  [rsp+40], rdi            # ni

    vxorps ymm5, ymm5, ymm5       # zero vector for clearing tmp rows
    vxorps xmm6, xmm6, xmm6       # zero scalar for tails

    # ----------------------------------------------------------------
    # Part 1:  tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # ----------------------------------------------------------------
    xor  eax, eax
    mov  rbx, [rsp]               # rbx = nj*8 (row stride of tmp and B)
    shl  rbx, 3

    mov  r10, r12                 # r10 = tmp row base
    mov  r11, r13                 # r11 = A row base
    mov  rdi, [rsp+40]            # i = ni
    test rdi, rdi
    jz   .p1_done

.i1_loop:
    # ---- zero the tmp row (nj doubles) ----
    mov  rsi, r10
    mov  r8, [rsp]                # nj
    mov  rcx, r8
    shr  r8, 2
    test r8, r8
    jz   .p1z_rem
.p1z_vec:
    vmovupd [rsi], ymm5
    add  rsi, 32
    dec  r8
    jnz  .p1z_vec
.p1z_rem:
    and  rcx, 3
    jz   .p1z_done
.p1z_scl:
    vmovsd [rsi], xmm6
    add  rsi, 8
    dec  rcx
    jnz  .p1z_scl
.p1z_done:

    # ---- accumulate over k: tmp_row += A[i][k] * B[k][:] ----
    mov  rcx, [rsp+8]             # nk
    test rcx, rcx
    jz   .p1_scale
    mov  rsi, r11                 # rsi = &A[i][k]
    mov  rdx, r14                 # rdx = &B[k][0]
.p1_k:
    vbroadcastsd ymm4, [rsi]      # ymm4 = A[i][k]
    add  rsi, 8

    mov  r8, [rsp]                # nj
    shr  r8, 2
    mov  r9, r10                  # r9 = &tmp[i][0]
    test r8, r8
    jz   .p1_k_rem
.p1_jv:
    vmovupd ymm0, [rdx]
    vmulpd  ymm0, ymm0, ymm4
    vmovupd ymm1, [r9]
    vaddpd  ymm1, ymm1, ymm0
    vmovupd [r9], ymm1
    add  rdx, 32
    add  r9, 32
    dec  r8
    jnz  .p1_jv
.p1_k_rem:
    mov  r8, [rsp]
    and  r8, 3
    jz   .p1_k_next
.p1_js:
    vmovsd  xmm0, [rdx]
    vmulsd  xmm0, xmm0, xmm4
    vmovsd  xmm1, [r9]
    vaddsd  xmm1, xmm1, xmm0
    vmovsd  [r9], xmm1
    add  rdx, 8
    add  r9, 8
    dec  r8
    jnz  .p1_js
.p1_k_next:
    add  rdx, rbx                 # next B row (nj*8)
    dec  rcx
    jnz  .p1_k

    # ---- scale tmp row by alpha ----
.p1_scale:
    vbroadcastsd ymm4, [rsp+24]   # ymm4 = alpha
    mov  rcx, [rsp]               # nj
    mov  r8, rcx
    shr  r8, 2
    mov  r9, r10
    test r8, r8
    jz   .p1s_rem
.p1s_vec:
    vmovupd ymm0, [r9]
    vmulpd  ymm0, ymm0, ymm4
    vmovupd [r9], ymm0
    add  r9, 32
    dec  r8
    jnz  .p1s_vec
.p1s_rem:
    mov  r8, [rsp]
    and  r8, 3
    jz   .p1s_done
.p1s_scl:
    vmovsd  xmm0, [r9]
    vmulsd  xmm0, xmm0, xmm4
    vmovsd  [r9], xmm0
    add  r9, 8
    dec  r8
    jnz  .p1s_scl
.p1s_done:
    add  r10, rbx                 # next tmp row (nj*8)
    mov  rax, [rsp+8]             # nk*8
    shl  rax, 3
    add  r11, rax                 # next A row
    dec  rdi
    jnz  .i1_loop

.p1_done:
    # ----------------------------------------------------------------
    # Part 2:  D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]
    # ----------------------------------------------------------------
    vbroadcastsd ymm5, [rsp+32]   # ymm5 = beta
    mov  rbx, [rsp+16]            # rbx = nl*8 (row stride of C and D)
    shl  rbx, 3
    mov  r10, r12                 # r10 = tmp row base
    mov  r11, r15                 # r11 = C base (row 0)
    mov  rdi, [rsp+40]            # i = ni
    test rdi, rdi
    jz   .p2_done

.i2_loop:
    # ---- scale D row by beta ----
    mov  r9, rbp                  # r9 = &D[i][0]
    mov  r8, [rsp+16]             # nl
    mov  rcx, r8
    shr  r8, 2
    test r8, r8
    jz   .p2b_rem
.p2b_vec:
    vmovupd ymm0, [r9]
    vmulpd  ymm0, ymm0, ymm5
    vmovupd [r9], ymm0
    add  r9, 32
    dec  r8
    jnz  .p2b_vec
.p2b_rem:
    and  rcx, 3
    jz   .p2b_done
.p2b_scl:
    vmovsd  xmm0, [r9]
    vmulsd  xmm0, xmm0, xmm5
    vmovsd  [r9], xmm0
    add  r9, 8
    dec  rcx
    jnz  .p2b_scl
.p2b_done:

    # ---- accumulate over j: D_row += tmp[i][j] * C[j][:] ----
    mov  rsi, r10                 # rsi = &tmp[i][0]
    mov  rdx, r11                 # rdx = &C[0][0]
    mov  rcx, [rsp]               # nj
    test rcx, rcx
    jz   .i2_next
.p2_j:
    vbroadcastsd ymm4, [rsi]      # ymm4 = tmp[i][j]
    add  rsi, 8

    mov  r8, [rsp+16]             # nl
    shr  r8, 2
    mov  r9, rbp                  # r9 = &D[i][0]
    test r8, r8
    jz   .p2_l_rem
.p2_lv:
    vmovupd ymm0, [rdx]
    vmulpd  ymm0, ymm0, ymm4
    vmovupd ymm1, [r9]
    vaddpd  ymm1, ymm1, ymm0
    vmovupd [r9], ymm1
    add  rdx, 32
    add  r9, 32
    dec  r8
    jnz  .p2_lv
.p2_l_rem:
    mov  r8, [rsp+16]
    and  r8, 3
    jz   .p2_l_next
.p2_ls:
    vmovsd  xmm0, [rdx]
    vmulsd  xmm0, xmm0, xmm4
    vmovsd  xmm1, [r9]
    vaddsd  xmm1, xmm1, xmm0
    vmovsd  [r9], xmm1
    add  rdx, 8
    add  r9, 8
    dec  r8
    jnz  .p2_ls
.p2_l_next:
    add  rdx, rbx                 # next C row (nl*8)
    dec  rcx
    jnz  .p2_j

.i2_next:
    mov  rax, [rsp]               # nj
    shl  rax, 3
    add  r10, rax                 # next tmp row (nj*8)
    add  rbp, rbx                 # next D row (nl*8)
    dec  rdi
    jnz  .i2_loop

.p2_done:
    vzeroupper
    add  rsp, 48
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    pop  rbp
    ret
