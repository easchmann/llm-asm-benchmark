# mm2(long ni, long nj, long nk, long nl,
#     double alpha, double beta,
#     double *tmp, const double *A, const double *B,
#     const double *C, double *D)
#
# Computes: D = alpha * A * B * C + beta * D
#   A : ni x nk, B : nk x nj, C : nj x nl, D : ni x nl, tmp : ni x nj
# All row-major, element (i,j) of a matrix with c columns at i*c + j.
#
# Strategy (AVX1 only, no calls, no AVX-512):
#   Phase 1: tmp(i,:) = sum_k A(i,k)*B(k,:) (contiguous in j), then
#            multiply row by alpha.
#   Phase 2: scale D(i,:) by beta, then D(i,:) += tmp(i,j)*C(j,:)
#            (contiguous in l).
#
    .text
    .globl mm2
    .type mm2, @function
mm2:
    # Load stack arguments before pushing (offsets valid at entry):
    # [rsp+8]=B, [rsp+16]=C, [rsp+24]=D
    mov r11, [rsp+8]            # B
    mov rax, [rsp+16]           # C
    mov r10, [rsp+24]           # D

    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16                 # local: [rsp] = current row index

    mov rbx, rdi                # ni
    mov rbp, rsi                # nj
    mov r12, rdx                # nk
    mov r13, rcx                # nl
    mov r14, r8                 # tmp
    mov r15, r9                 # A
    mov r8, r11                 # B
    mov r9, rax                 # C

    vxorps ymm0, ymm0, ymm0     # zero vector for clearing tmp rows

# ---------------- PHASE 1: tmp = alpha * A * B ----------------
    mov qword ptr [rsp], 0      # i = 0
.Lp1_i:
    mov rax, [rsp]
    imul rax, rbp
    shl rax, 3
    lea rcx, [r14 + rax]        # rcx = tmp row i (fixed for the row)
    mov rax, [rsp]
    imul rax, r12
    shl rax, 3
    lea rdx, [r15 + rax]        # rdx = A row i, advances +8 per k

    # ---- zero this tmp row ----
    mov rdi, rcx
    mov r11, rbp
    shr r11, 2
    test r11, r11
    jz .Lp1_ztail
.Lp1_zblk:
    vmovupd [rdi], ymm0
    add rdi, 32
    sub r11, 1
    jnz .Lp1_zblk
.Lp1_ztail:
    mov r11, rbp
    and r11, 3
    test r11, r11
    jz .Lp1_zdone
.Lp1_zs:
    vmovsd [rdi], xmm0          # store 0.0
    add rdi, 8
    sub r11, 1
    jnz .Lp1_zs
.Lp1_zdone:

    # ---- accumulate over k ----
    xor rax, rax                # k = 0
.Lp1_k:
    # rsi = Brow = B + k*nj*8
    mov rsi, rax
    imul rsi, rbp
    shl rsi, 3
    add rsi, r8
    vmovddup ymm2, qword ptr [rdx]      # broadcast A(i,k); low lane = A(i,k)

    # full 4-wide blocks over j
    mov rdi, rcx
    mov r11, rbp
    shr r11, 2
    test r11, r11
    jz .Lp1_jtail
.Lp1_jblk:
    vmovupd ymm1, [rsi]         # B(k, j..j+3)
    vmulpd ymm3, ymm1, ymm2
    vaddpd ymm3, ymm3, [rdi]    # add current tmp(i, j..j+3)
    vmovupd [rdi], ymm3
    add rsi, 32
    add rdi, 32
    sub r11, 1
    jnz .Lp1_jblk

.Lp1_jtail:
    # scalar remainder (rsi/rdi already point at tail start)
    mov r11, rbp
    and r11, 3
    test r11, r11
    jz .Lp1_jdone
.Lp1_js:
    vmovsd xmm1, [rsi]          # B(k,j)
    vmulsd xmm1, xmm1, xmm2     # * A(i,k)
    vaddsd xmm1, xmm1, [rdi]    # + tmp(i,j)
    vmovsd [rdi], xmm1
    add rsi, 8
    add rdi, 8
    sub r11, 1
    jnz .Lp1_js
.Lp1_jdone:
    add rdx, 8                  # next A(i,k)
    inc rax
    cmp rax, r12
    jl .Lp1_k

    # ---- multiply tmp row by alpha ----
    vmovddup ymm4, xmm0         # broadcast alpha; low lane = alpha
    mov rdi, rcx
    mov r11, rbp
    shr r11, 2
    test r11, r11
    jz .Lp1_atail
.Lp1_ablk:
    vmovupd ymm1, [rdi]
    vmulpd ymm1, ymm1, ymm4
    vmovupd [rdi], ymm1
    add rdi, 32
    sub r11, 1
    jnz .Lp1_ablk
.Lp1_atail:
    mov r11, rbp
    and r11, 3
    test r11, r11
    jz .Lp1_adone
.Lp1_as:
    vmovsd xmm1, [rdi]
    vmulsd xmm1, xmm1, xmm4
    vmovsd [rdi], xmm1
    add rdi, 8
    sub r11, 1
    jnz .Lp1_as
.Lp1_adone:
    inc qword ptr [rsp]
    mov rax, [rsp]
    cmp rax, rbx
    jl .Lp1_i

# ---------------- PHASE 2: D = beta*D + tmp * C ----------------
    mov qword ptr [rsp], 0      # i = 0
.Lp2_i:
    mov rax, [rsp]
    imul rax, r13
    shl rax, 3
    lea rdx, [r10 + rax]        # rdx = D row i (base for l loop resets)
    mov rax, [rsp]
    imul rax, rbp
    shl rax, 3
    lea rcx, [r14 + rax]        # rcx = tmp row i, advances +8 per j

    # ---- scale D row by beta ----
    vmovddup ymm4, xmm1         # broadcast beta; low lane = beta
    mov rdi, rdx
    mov r11, r13
    shr r11, 2
    test r11, r11
    jz .Lp2_btail
.Lp2_bblk:
    vmovupd ymm1, [rdi]
    vmulpd ymm1, ymm1, ymm4
    vmovupd [rdi], ymm1
    add rdi, 32
    sub r11, 1
    jnz .Lp2_bblk
.Lp2_btail:
    mov r11, r13
    and r11, 3
    test r11, r11
    jz .Lp2_bdone
.Lp2_bs:
    vmovsd xmm1, [rdi]
    vmulsd xmm1, xmm1, xmm4
    vmovsd [rdi], xmm1
    add rdi, 8
    sub r11, 1
    jnz .Lp2_bs
.Lp2_bdone:

    # ---- j loop: D(i,:) += tmp(i,j) * C(j,:) ----
    xor rax, rax                # j = 0
.Lp2_j:
    vmovddup ymm2, qword ptr [rcx]      # broadcast tmp(i,j); low lane = value
    add rcx, 8
    # rsi = Cj = C + j*nl*8
    mov rsi, rax
    imul rsi, r13
    shl rsi, 3
    add rsi, r9

    # full 4-wide blocks over l
    mov rdi, rdx
    mov r11, r13
    shr r11, 2
    test r11, r11
    jz .Lp2_ltail
.Lp2_lblk:
    vmovupd ymm1, [rsi]         # C(j, l..l+3)
    vmulpd ymm1, ymm1, ymm2
    vaddpd ymm1, ymm1, [rdi]    # + current D(i, l..l+3)
    vmovupd [rdi], ymm1
    add rsi, 32
    add rdi, 32
    sub r11, 1
    jnz .Lp2_lblk

.Lp2_ltail:
    # scalar remainder (rsi/rdi already point at tail start)
    mov r11, r13
    and r11, 3
    test r11, r11
    jz .Lp2_ldone
.Lp2_ls:
    vmovsd xmm1, [rsi]          # C(j,l)
    vmulsd xmm1, xmm1, xmm2     # * tmp(i,j)
    vaddsd xmm1, xmm1, [rdi]    # + D(i,l)
    vmovsd [rdi], xmm1
    add rsi, 8
    add rdi, 8
    sub r11, 1
    jnz .Lp2_ls
.Lp2_ldone:
    inc rax
    cmp rax, rbp
    jl .Lp2_j

    inc qword ptr [rsp]
    mov rax, [rsp]
    cmp rax, rbx
    jl .Lp2_i

    vzeroupper
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
    .size mm2, .-mm2
