# mm2 - 2-step matrix multiply
#   tmp[i][j] = sum_k (alpha*A[i][k]) * B[k][j]
#   D[i][j]   = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
# AT&T syntax, System V AMD64 ABI, GNU assembler.
#
# Args: rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
#       stack: B at 16(%rbp), C at 24(%rbp), D at 32(%rbp)
# Locals: -48(%rbp)=nk -56(%rbp)=nl -64(%rbp)=A -72(%rbp)=B -80(%rbp)=C

    .text
    .globl mm2
    .type  mm2, @function
mm2:
    push  %rbp
    mov   %rsp, %rbp
    push  %rbx
    push  %r12
    push  %r13
    push  %r14
    push  %r15
    sub   $56, %rsp

    # ---- save arguments ----
    mov   %rdi, %r12                # r12 = ni
    mov   %rsi, %r13                # r13 = nj
    mov   %rdx, -48(%rbp)           # nk
    mov   %rcx, -56(%rbp)           # nl
    mov   %r8,  %r14                # r14 = tmp base
    mov   %r9,  -64(%rbp)           # A base
    mov   16(%rbp), %rax
    mov   %rax, -72(%rbp)           # B base
    mov   24(%rbp), %rax
    mov   %rax, -80(%rbp)           # C base
    mov   32(%rbp), %r15            # r15 = D base

    vmovapd %xmm0, %xmm8            # xmm8 = alpha (whole run)
    vmovapd %xmm1, %xmm9            # xmm9 = beta  (whole run)

# =====================================================================
# Phase 1: tmp[i][j] = sum_k (alpha*A[i][k]) * B[k][j]
# =====================================================================
    xor   %ebx, %ebx                # i = 0
.Lp1_i:
    cmp   %r12, %rbx
    jge   .Lp1_idone

    # r10 = &tmp[i*nj]  (row base)
    mov   %rbx, %r10
    imul  %r13, %r10
    shl   $3, %r10
    add   %r14, %r10

    # zero the whole tmp row
    mov   %r13, %rcx
    mov   %r10, %rdi
    vpxor %ymm7, %ymm7, %ymm7
.Lp1_zv:
    cmp   $4, %rcx
    jb    .Lp1_zs
    vmovupd %ymm7, (%rdi)
    add   $32, %rdi
    sub   $4, %rcx
    jmp   .Lp1_zv
.Lp1_zs:
    test  %rcx, %rcx
    jz    .Lp1_zdone
    vmovsd %xmm7, (%rdi)
    add   $8, %rdi
    dec   %rcx
    jnz   .Lp1_zs
.Lp1_zdone:

    xor   %edx, %edx                # k = 0
.Lp1_k:
    cmp   -48(%rbp), %rdx
    jge   .Lp1_kdone

    # a = alpha * A[i*nk + k]
    mov   %rbx, %rax
    imul  -48(%rbp), %rax           # i*nk
    add   %rdx, %rax                # + k
    vmulsd (%r9,%rax,8), %xmm8, %xmm2
    vbroadcastsd %xmm2, %ymm1       # ymm1 = {a,a,a,a}   <-- per-k scalar

    # r11 = &B[k*nj] (row base)
    mov   -72(%rbp), %r11
    mov   %rdx, %rax
    imul  %r13, %rax                # k*nj
    shl   $3, %rax
    add   %rax, %r11

    # r10 = tmp row base (reset each k)
    mov   %rbx, %r10
    imul  %r13, %r10
    shl   $3, %r10
    add   %r14, %r10

    # vector part: 4 columns at a time
    mov   %r13, %rcx
    and   $-4, %rcx
    jz    .Lp1_tail
.Lp1_v:
    vmulpd  (%r11), %ymm1, %ymm0    # a * B[k][j..j+3]
    vmovupd (%r10), %ymm2           # load tmp[j..j+3]
    vaddpd  %ymm0, %ymm2, %ymm2     # tmp[j..j+3] += prod
    vmovupd %ymm2, (%r10)
    add   $32, %r10
    add   $32, %r11
    sub   $4, %rcx
    jnz   .Lp1_v
.Lp1_tail:
    # scalar tail for remaining (nj & 3) columns; r10/r11 already there
    mov   %r13, %rcx
    and   $3, %rcx
    jz    .Lp1_knext
.Lp1_st:
    vmulsd (%r11), %xmm1, %xmm3     # a * B[k][j]
    vaddsd (%r10), %xmm3, %xmm4     # tmp[j] += prod
    vmovsd %xmm4, (%r10)
    add   $8, %r10
    add   $8, %r11
    dec   %rcx
    jnz   .Lp1_st
.Lp1_knext:
    inc   %rdx
    jmp   .Lp1_k
.Lp1_kdone:
    inc   %rbx
    jmp   .Lp1_i
.Lp1_idone:

# =====================================================================
# Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
# =====================================================================
    xor   %ebx, %ebx                # i = 0
.Lp2_i:
    cmp   %r12, %rbx
    jge   .Lp2_idone

    # r10 = &D[i*nl] (row base)
    mov   %rbx, %r10
    imul  -56(%rbp), %r10
    shl   $3, %r10
    add   %r15, %r10

    # D row *= beta
    vbroadcastsd %xmm9, %ymm1
    mov   -56(%rbp), %rcx
    mov   %r10, %rdi
.Lp2_bv:
    cmp   $4, %rcx
    jb    .Lp2_bs
    vmulpd  (%rdi), %ymm1, %ymm0
    vmovupd %ymm0, (%rdi)
    add   $32, %rdi
    sub   $4, %rcx
    jmp   .Lp2_bv
.Lp2_bs:
    test  %rcx, %rcx
    jz    .Lp2_bdone
    vmulsd (%rdi), %xmm9, %xmm0
    vmovsd %xmm0, (%rdi)
    add   $8, %rdi
    dec   %rcx
    jnz   .Lp2_bs
.Lp2_bdone:

    xor   %edx, %edx                # k = 0
.Lp2_k:
    cmp   %r13, %rdx
    jge   .Lp2_kdone

    # rax = &tmp[i*nj + k], broadcast
    mov   %rbx, %rax
    imul  %r13, %rax                # i*nj
    add   %rdx, %rax                # + k
    lea   (%r14,%rax,8), %rax
    vbroadcastsd (%rax), %ymm1      # ymm1 = {t,t,t,t}

    # r11 = &C[k*nl] (row base)
    mov   -80(%rbp), %r11
    mov   %rdx, %rax
    imul  -56(%rbp), %rax           # k*nl
    shl   $3, %rax
    add   %rax, %r11

    # r10 = D row base (reset each k)
    mov   %rbx, %r10
    imul  -56(%rbp), %r10
    shl   $3, %r10
    add   %r15, %r10

    # vector part over columns
    mov   -56(%rbp), %rcx
    and   $-4, %rcx
    jz    .Lp2_tail
.Lp2_v:
    vmulpd  (%r11), %ymm1, %ymm0    # t * C[k][j..j+3]
    vmovupd (%r10), %ymm2           # load D[j..j+3]
    vaddpd  %ymm0, %ymm2, %ymm2     # D[j..j+3] += prod
    vmovupd %ymm2, (%r10)
    add   $32, %r10
    add   $32, %r11
    sub   $4, %rcx
    jnz   .Lp2_v
.Lp2_tail:
    # scalar tail for remaining (nl & 3) columns; r10/r11 already at tail
    mov   -56(%rbp), %rcx
    and   $3, %rcx
    jz    .Lp2_knext
.Lp2_st:
    vmulsd (%r11), %xmm1, %xmm3     # t * C[k][j]
    vaddsd (%r10), %xmm3, %xmm4     # D[j] += prod
    vmovsd %xmm4, (%r10)
    add   $8, %r10
    add   $8, %r11
    dec   %rcx
    jnz   .Lp2_st
.Lp2_knext:
    inc   %rdx
    jmp   .Lp2_k
.Lp2_kdone:
    inc   %rbx
    jmp   .Lp2_i
.Lp2_idone:

    add   $56, %rsp
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbx
    pop   %rbp
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
