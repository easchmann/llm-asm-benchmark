# mm2(long ni, long nj, long nk, long nl,
#     double alpha, double beta,
#     double *tmp, const double *A, const double *B,
#     const double *C, double *D)
#
# Computes: D = alpha * A * B * C + beta * D
#   A : ni x nk, B : nk x nj, C : nj x nl, D : ni x nl, tmp : ni x nj
# All row-major, element (i,j) of a matrix with c columns at i*c + j.
#
# Strategy (AVX/AVX2 only, no calls, no AVX-512):
#   Phase 1: tmp(i,:) = sum_k A(i,k)*B(k,:) (contiguous in j), then
#            multiply row by alpha.
#   Phase 2: scale D(i,:) by beta, then D(i,:) += tmp(i,j)*C(j,:)
#            (contiguous in l).
# alpha and beta are saved in a small stack frame because xmm0/xmm1
# are reused as working registers.

    .text
    .globl mm2
    .type mm2, @function
mm2:
    # Load stack arguments before pushing (offsets valid at entry):
    # [rsp+8]=B, [rsp+16]=C, [rsp+24]=D
    mov 8(%rsp), %r11                  # B
    mov 16(%rsp), %rax                 # C
    mov 24(%rsp), %r10                 # D

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp                      # local: (%rsp) = alpha copy,
                                       #        8(%rsp) = beta copy,
                                       #        16(%rsp) = current row index i

    movsd %xmm0, (%rsp)                # save alpha
    movsd %xmm1, 8(%rsp)               # save beta

    mov %rdi, %rbx                     # ni
    mov %rsi, %rbp                     # nj
    mov %rdx, %r12                     # nk
    mov %rcx, %r13                     # nl
    mov %r8, %r14                      # tmp
    mov %r9, %r15                      # A
    mov %r11, %r8                      # B
    mov %rax, %r9                      # C

    vxorps %ymm0, %ymm0, %ymm0         # zero vector for clearing tmp rows

# ---------------- PHASE 1: tmp = alpha * A * B ----------------
    movq $0, 16(%rsp)                  # i = 0
.Lp1_i:
    mov 16(%rsp), %rax
    imul %rbp, %rax
    shl $3, %rax
    lea (%r14,%rax), %rcx              # rcx = tmp row i, advances +32/8 per j block
    mov 16(%rsp), %rax
    imul %r12, %rax
    shl $3, %rax
    lea (%r15,%rax), %rdx              # rdx = A row i, advances +8 per k

    # ---- zero this tmp row ----
    mov %rcx, %rdi
    mov %rbp, %r11
    shr $2, %r11
    test %r11, %r11
    jz .Lp1_ztail
.Lp1_zblk:
    vmovupd %ymm0, (%rdi)
    add $32, %rdi
    sub $1, %r11
    jnz .Lp1_zblk
.Lp1_ztail:
    mov %rbp, %r11
    and $3, %r11
    test %r11, %r11
    jz .Lp1_zdone
.Lp1_zs:
    vmovsd %xmm0, (%rdi)               # store 0.0
    add $8, %rdi
    sub $1, %r11
    jnz .Lp1_zs
.Lp1_zdone:

    # ---- accumulate over k ----
    xor %rax, %rax                     # k = 0
.Lp1_k:
    # rsi = Brow = B + k*nj*8
    mov %rax, %rsi
    imul %rbp, %rsi
    shl $3, %rsi
    add %r8, %rsi
    vbroadcastsd (%rdx), %ymm2         # broadcast A(i,k); low lane = A(i,k)

    # full 4-wide blocks over j
    mov %rcx, %rdi
    mov %rbp, %r11
    shr $2, %r11
    test %r11, %r11
    jz .Lp1_jtail
.Lp1_jblk:
    vmovupd (%rsi), %ymm1              # B(k, j..j+3)
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd (%rdi), %ymm3, %ymm3        # + current tmp(i, j..j+3)
    vmovupd %ymm3, (%rdi)
    add $32, %rsi
    add $32, %rdi
    sub $1, %r11
    jnz .Lp1_jblk

.Lp1_jtail:
    # scalar remainder (rsi/rdi already point at tail start)
    mov %rbp, %r11
    and $3, %r11
    test %r11, %r11
    jz .Lp1_jdone
.Lp1_js:
    vmovsd (%rsi), %xmm1               # B(k,j)
    vmulsd %xmm2, %xmm1, %xmm1         # * A(i,k)
    vaddsd (%rdi), %xmm1, %xmm1        # + tmp(i,j)
    vmovsd %xmm1, (%rdi)
    add $8, %rsi
    add $8, %rdi
    sub $1, %r11
    jnz .Lp1_js
.Lp1_jdone:
    add $8, %rdx                       # next A(i,k)
    inc %rax
    cmp %r12, %rax
    jl .Lp1_k

    # ---- multiply tmp row by alpha ----
    vbroadcastsd (%rsp), %ymm4         # broadcast alpha; low lane = alpha
    mov %rcx, %rdi
    mov %rbp, %r11
    shr $2, %r11
    test %r11, %r11
    jz .Lp1_atail
.Lp1_ablk:
    vmovupd (%rdi), %ymm1
    vmulpd %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    add $32, %rdi
    sub $1, %r11
    jnz .Lp1_ablk
.Lp1_atail:
    mov %rbp, %r11
    and $3, %r11
    test %r11, %r11
    jz .Lp1_adone
.Lp1_as:
    vmovsd (%rdi), %xmm1
    vmulsd %xmm4, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi)
    add $8, %rdi
    sub $1, %r11
    jnz .Lp1_as
.Lp1_adone:
    incq 16(%rsp)
    mov 16(%rsp), %rax
    cmp %rbx, %rax
    jl .Lp1_i

# ---------------- PHASE 2: D = beta*D + tmp * C ----------------
    movq $0, 16(%rsp)                  # i = 0
.Lp2_i:
    mov 16(%rsp), %rax
    imul %r13, %rax
    shl $3, %rax
    lea (%r10,%rax), %rdx              # rdx = D row i (base for l loop resets)
    mov 16(%rsp), %rax
    imul %rbp, %rax
    shl $3, %rax
    lea (%r14,%rax), %rcx              # rcx = tmp row i, advances +8 per j

    # ---- scale D row by beta ----
    vbroadcastsd 8(%rsp), %ymm4        # broadcast beta; low lane = beta
    mov %rdx, %rdi
    mov %r13, %r11
    shr $2, %r11
    test %r11, %r11
    jz .Lp2_btail
.Lp2_bblk:
    vmovupd (%rdi), %ymm1
    vmulpd %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    add $32, %rdi
    sub $1, %r11
    jnz .Lp2_bblk
.Lp2_btail:
    mov %r13, %r11
    and $3, %r11
    test %r11, %r11
    jz .Lp2_bdone
.Lp2_bs:
    vmovsd (%rdi), %xmm1
    vmulsd %xmm4, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi)
    add $8, %rdi
    sub $1, %r11
    jnz .Lp2_bs
.Lp2_bdone:

    # ---- j loop: D(i,:) += tmp(i,j) * C(j,:) ----
    xor %rax, %rax                     # j = 0
.Lp2_j:
    vbroadcastsd (%rcx), %ymm2         # broadcast tmp(i,j); low lane = value
    add $8, %rcx
    # rsi = Cj = C + j*nl*8
    mov %rax, %rsi
    imul %r13, %rsi
    shl $3, %rsi
    add %r9, %rsi

    # full 4-wide blocks over l
    mov %rdx, %rdi
    mov %r13, %r11
    shr $2, %r11
    test %r11, %r11
    jz .Lp2_ltail
.Lp2_lblk:
    vmovupd (%rsi), %ymm1              # C(j, l..l+3)
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd (%rdi), %ymm1, %ymm1        # + current D(i, l..l+3)
    vmovupd %ymm1, (%rdi)
    add $32, %rsi
    add $32, %rdi
    sub $1, %r11
    jnz .Lp2_lblk

.Lp2_ltail:
    # scalar remainder (rsi/rdi already point at tail start)
    mov %r13, %r11
    and $3, %r11
    test %r11, %r11
    jz .Lp2_ldone
.Lp2_ls:
    vmovsd (%rsi), %xmm1               # C(j,l)
    vmulsd %xmm2, %xmm1, %xmm1         # * tmp(i,j)
    vaddsd (%rdi), %xmm1, %xmm1        # + D(i,l)
    vmovsd %xmm1, (%rdi)
    add $8, %rsi
    add $8, %rdi
    sub $1, %r11
    jnz .Lp2_ls
.Lp2_ldone:
    inc %rax
    cmp %rbp, %rax
    jl .Lp2_j

    incq 16(%rsp)
    mov 16(%rsp), %rax
    cmp %rbx, %rax
    jl .Lp2_i

    vzeroupper
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size mm2, .-mm2
