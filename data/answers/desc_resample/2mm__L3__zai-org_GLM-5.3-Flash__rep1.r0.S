# mm2.S -- GNU as, AT&T syntax, x86-64 System V
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# tmp = alpha * (A @ B)          (ni x nj)
# D   = beta  * D + tmp @ C      (ni x nl)
#
# All matrices row-major. Uses AVX/AVX2 (no AVX-512, no FMA needed,
# no external calls).

    .text
    .p2align 4
    .globl mm2
    .type  mm2, @function
mm2:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $40, %rsp                # keep rsp 16-byte aligned

    # save scalar arguments
    vmovsd %xmm0, (%rsp)            # alpha
    vmovsd %xmm1, 8(%rsp)           # beta

    # integer arguments
    mov    %rdi, %r13               # ni
    mov    %rsi, %r14               # nj
    mov    %rdx, %r15               # nk
    mov    %rcx, 16(%rsp)           # nl (saved for phase 2)

    # stack arguments: B at entry+8, C at entry+16, D at entry+24
    # entry rsp = current rsp + 48 (pushes) + 40 (sub)  => offsets 96/104/112
    mov    96(%rsp), %rbx           # B
    mov    104(%rsp), %rbp          # C
    mov    112(%rsp), %r12          # D
    # r8 = tmp, r9 = A, ymm15 reserved below for beta

# ---------------------------------------------------------------------
# Phase 1:  tmp(i,*) = sum_k A(i,k) * B(k,*),  then tmp row *= alpha
# ---------------------------------------------------------------------
    mov    %r8, %r10                # tmp row pointer
    mov    %r9, %r11                # A row pointer
    xor    %edi, %edi               # i = 0
.Lp1_i:
    # ---- zero tmp row ----
    mov    %r10, %rax
    mov    %r14, %rcx               # count = nj
    vxorpd %ymm0, %ymm0, %ymm0
.Lp1_zv:
    cmp    $4, %rcx
    jl     .Lp1_zr
    vmovupd %ymm0, (%rax)
    add    $32, %rax
    sub    $4, %rcx
    jmp    .Lp1_zv
.Lp1_zr:
    test   %rcx, %rcx
    jz     .Lp1_zd
.Lp1_zs:
    vmovsd %xmm0, (%rax)
    add    $8, %rax
    dec    %rcx
    jnz    .Lp1_zs
.Lp1_zd:
    mov    %rbx, %rsi               # B row cursor (row k)
    xor    %edx, %edx               # k = 0
.Lp1_k:
    vmovsd (%r11,%rdx,8), %xmm2     # A(i,k)
    vbroadcastsd %xmm2, %ymm2
    mov    %r10, %rax               # restart tmp row cursor
    mov    %r14, %rcx               # count = nj
.Lp1_jv:
    cmp    $4, %rcx
    jl     .Lp1_jr
    vmulpd (%rsi), %ymm2, %ymm1     # b * B(k, j..j+3)
    vaddpd (%rax), %ymm1, %ymm1     # += tmp(j..j+3)
    vmovupd %ymm1, (%rax)
    add    $32, %rsi
    add    $32, %rax
    sub    $4, %rcx
    jmp    .Lp1_jv
.Lp1_jr:
    test   %rcx, %rcx
    jz     .Lp1_kn
.Lp1_js:
    vmovsd (%rsi), %xmm3            # B(k,j)
    vmulsd %xmm2, %xmm3, %xmm3      # * A(i,k)
    vaddsd (%rax), %xmm3, %xmm3     # + tmp(j)
    vmovsd %xmm3, (%rax)
    add    $8, %rsi
    add    $8, %rax
    dec    %rcx
    jnz    .Lp1_js
.Lp1_kn:
    inc    %rdx
    cmp    %r15, %rdx
    jl     .Lp1_k
    # ---- scale tmp row by alpha ----
    mov    %r10, %rax
    mov    %r14, %rcx
    vbroadcastsd (%rsp), %ymm2      # alpha broadcast
.Lp1_av:
    cmp    $4, %rcx
    jl     .Lp1_ar
    vmulpd (%rax), %ymm2, %ymm1
    vmovupd %ymm1, (%rax)
    add    $32, %rax
    sub    $4, %rcx
    jmp    .Lp1_av
.Lp1_ar:
    test   %rcx, %rcx
    jz     .Lp1_in
.Lp1_as:
    vmovsd (%rax), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rax)
    add    $8, %rax
    dec    %rcx
    jnz    .Lp1_as
.Lp1_in:
    lea    (%r10,%r14,8), %r10      # next tmp row
    lea    (%r11,%r15,8), %r11      # next A row
    inc    %edi
    cmp    %r13, %edi
    jl     .Lp1_i

# ---------------------------------------------------------------------
# Phase 2:  D(i,*) = beta*D(i,*) + sum_j tmp(i,j) * C(j,*)
# ---------------------------------------------------------------------
    mov    %r13, 32(%rsp)           # save ni for loop bound
    mov    16(%rsp), %r13           # r13 = nl (row stride of C)
    vbroadcastsd 8(%rsp), %ymm15    # beta broadcast (kept in ymm15)

    mov    %r8, %r10                # tmp row pointer
    mov    %r12, %r11               # D row pointer (advances continuously)
    xor    %edi, %edi               # i = 0
.Lp2_i:
    xor    %ebx, %ebx               # byte offset of current column block
    mov    %r13, %rdx               # remaining columns
.Lp2_b:
    cmp    $4, %rdx
    jl     .Lp2_s
    # ---- vector block of 4 columns ----
    vmovupd (%r11), %ymm0
    vmulpd %ymm15, %ymm0, %ymm0     # acc = beta * D(i, l..l+3)
    mov    %r10, %rax               # tmp row cursor
    lea    (%rbp,%rbx,1), %rsi      # C row cursor at column l
    xor    %ecx, %ecx               # j = 0
.Lp2_j:
    cmp    %r14, %rcx
    jge    .Lp2_t
    vmovsd (%rax), %xmm2            # tmp(i,j)
    vbroadcastsd %xmm2, %ymm2
    vmulpd (%rsi), %ymm2, %ymm1     # t * C(j, l..l+3)
    vaddpd %ymm1, %ymm0, %ymm0      # acc += ...
    add    $8, %rax
    lea    (%rsi,%r13,8), %rsi      # next C row
    inc    %rcx
    jmp    .Lp2_j
.Lp2_t:
    vmovupd %ymm0, (%r11)
    add    $32, %rbx
    add    $32, %r11
    sub    $4, %rdx
    jmp    .Lp2_b
.Lp2_s:
    # ---- scalar remainder (up to 3 columns) ----
    test   %rdx, %rdx
    jz     .Lp2_in
.Lp2_sl:
    vmovsd (%r11), %xmm3
    vmulsd %xmm15, %xmm3, %xmm3     # acc = beta * D(i,l)
    mov    %r10, %rax
    lea    (%rbp,%rbx,1), %rsi      # C row cursor at column l
    xor    %ecx, %ecx
.Lp2_sj:
    cmp    %r14, %rcx
    jge    .Lp2_ss
    vmovsd (%rax), %xmm2            # tmp(i,j)
    vmulsd (%rsi), %xmm2, %xmm2     # * C(j,l)
    vaddsd %xmm2, %xmm3, %xmm3
    add    $8, %rax
    lea    (%rsi,%r13,8), %rsi      # next C row
    inc    %rcx
    jmp    .Lp2_sj
.Lp2_ss:
    vmovsd %xmm3, (%r11)
    add    $8, %rbx
    add    $8, %r11
    dec    %rdx
    jnz    .Lp2_sl
.Lp2_in:
    lea    (%r10,%r14,8), %r10      # next tmp row
    inc    %edi
    cmp    32(%rsp), %rdi
    jl     .Lp2_i

    add    $40, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size mm2, .-mm2
