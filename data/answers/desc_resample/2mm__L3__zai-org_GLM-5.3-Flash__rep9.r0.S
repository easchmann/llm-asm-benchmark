# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Computes: tmp = alpha * (A @ B);  D = beta * D + tmp @ C
#
# System V AMD64 argument mapping:
#   ni  -> rdi        nj  -> rsi        nk  -> rdx        nl  -> rcx
#   alpha -> xmm0     beta  -> xmm1
#   tmp -> r8         A   -> r9
#   B   -> 8(%rsp)    C   -> 16(%rsp)   D   -> 24(%rsp)   (at entry, after ret addr)

    .text
    .globl  mm2
    .type   mm2, @function
    .p2align 4
mm2:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $72, %rsp              # local slots; keeps %rsp 16-byte aligned

    # Save stack arguments (entry %rsp = current %rsp + 48 + 72 = %rsp + 120)
    mov     128(%rsp), %rax
    mov     %rax, 40(%rsp)         # B
    mov     136(%rsp), %rax
    mov     %rax, 56(%rsp)         # C
    mov     144(%rsp), %rax
    mov     %rax, 64(%rsp)         # D
    vmovsd  %xmm0, (%rsp)          # alpha
    vmovsd  %xmm1, 8(%rsp)         # beta
    mov     %rdi, 48(%rsp)         # ni
    mov     %rsi, 16(%rsp)         # nj
    mov     %rdx, 24(%rsp)         # nk
    mov     %rcx, 32(%rsp)         # nl

# ---------------- Phase 1: tmp = alpha * (A @ B) ----------------
# Row pointers: %r14 walks A[i][k], %r15 is tmp row base for row i.
# Per row: zero tmp row, then for each k add A[i][k] * B_row into the
# tmp row (vectorized over j in blocks of 4 + scalar tail), finally
# scale the row by alpha.
    mov     %r8, %r15              # tmp row pointer
    mov     %r9, %r14              # A row pointer
    mov     48(%rsp), %r13         # i = ni
.Li1:
    mov     40(%rsp), %rbx         # B row pointer (reset per row)
    mov     24(%rsp), %r12         # k = nk

    # zero the tmp row (nj doubles at %r15)
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     16(%rsp), %rsi         # nj
    mov     %r15, %rdi
    mov     %rsi, %rcx
    shr     $2, %rcx
    jz      .L1zt
.L1zv:
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    sub     $1, %rcx
    jne     .L1zv
.L1zt:
    mov     %rsi, %rcx
    and     $3, %ecx
    jz      .L1zdone
.L1zl:
    vmovsd  %xmm0, (%rdi)
    add     $8, %rdi
    sub     $1, %ecx
    jne     .L1zl
.L1zdone:

.L1k:
    test    %r12, %r12
    jz      .L1kend
    vbroadcastsd (%r14), %ymm1      # a = A[i][k]
    mov     16(%rsp), %r10          # nj
    mov     %r15, %rdi              # tmp row
    mov     %rbx, %rax              # B row (k-th)
    mov     %r10, %rcx
    shr     $2, %rcx
    jz      .L1jt
.L1jv:
    vmovupd (%rax), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2     # a * B[k][j..j+3]
    vmovupd (%rdi), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    add     $32, %rax
    add     $32, %rdi
    sub     $1, %rcx
    jne     .L1jv
.L1jt:
    mov     %r10, %rcx
    and     $3, %ecx
    jz      .L1jdone
.L1jl:
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rdi), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi)
    add     $8, %rax
    add     $8, %rdi
    sub     $1, %ecx
    jne     .L1jl
.L1jdone:
    add     $8, %r14                # next A element
    add     16(%rsp), %rbx          # next B row
    sub     $1, %r12
    jne     .L1k
.L1kend:

    # scale tmp row by alpha
    vbroadcastsd (%rsp), %ymm4
    mov     16(%rsp), %rcx
    mov     %r15, %rdi
    shr     $2, %rcx
    jz      .L1st
.L1sv:
    vmovupd (%rdi), %ymm3
    vmulpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    add     $32, %rdi
    sub     $1, %rcx
    jne     .L1sv
.L1st:
    mov     16(%rsp), %rcx
    and     $3, %ecx
    jz      .L1sdone
.L1sl:
    vmovsd  (%rdi), %xmm3
    vmulsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi)
    add     $8, %rdi
    sub     $1, %ecx
    jne     .L1sl
.L1sdone:
    add     16(%rsp), %r15          # advance to next tmp row
    sub     $1, %r13
    jne     .Li1

# ---------------- Phase 2: D = beta * D + tmp @ C ----------------
# For each row i: column blocks of 4 of D are loaded, scaled by beta,
# accumulated over j with tmp[i][j] * C[j][l..l+3], then stored back.
    mov     64(%rsp), %r14          # D base
    mov     48(%rsp), %rdi          # i counter
    mov     %r8, %r15               # tmp row base
    mov     32(%rsp), %r9
    shl     $3, %r9                 # nl * 8 (row stride of C and D)
    vbroadcastsd 8(%rsp), %ymm6      # beta
    mov     56(%rsp), %rbp          # C base
.L2row:
    mov     %r14, %rdx              # column pointer within D row
    mov     32(%rsp), %rcx
    shr     $2, %rcx                # number of 4-column blocks
    jz      .L2t
.L2v:
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm6, %ymm5, %ymm5     # beta * D[i][l..l+3]
    mov     %r15, %r11              # tmp[i] row
    mov     %rbp, %rax              # C base
    mov     16(%rsp), %r10          # nj
.L2j:
    vbroadcastsd (%r11), %ymm7      # tmp[i][j]
    vmulpd  (%rax), %ymm7, %ymm7    # * C[j][l..l+3]
    vaddpd  %ymm7, %ymm5, %ymm5
    add     $8, %r11
    add     %r9, %rax               # next C row
    sub     $1, %r10
    jne     .L2j
    vmovupd %ymm5, (%rdx)
    add     $32, %rdx
    sub     $1, %rcx
    jne     .L2v
.L2t:
    mov     32(%rsp), %rcx
    and     $3, %ecx
    jz      .L2rdone
.L2tl:
    vmovsd  (%rdx), %xmm5
    vmulsd  8(%rsp), %xmm5, %xmm5   # * beta
    mov     %r15, %r11
    mov     %rbp, %rax
    mov     16(%rsp), %r10
.L2jl:
    vmovsd  (%r11), %xmm3
    vmulsd  (%rax), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    add     $8, %r11
    add     %r9, %rax
    sub     $1, %r10
    jne     .L2jl
    vmovsd  %xmm5, (%rdx)
    add     $8, %rdx
    sub     $1, %ecx
    jne     .L2tl
.L2rdone:
    add     %r9, %r14               # next D row
    add     16(%rsp), %r15          # next tmp row
    sub     $1, %rdi
    jne     .L2row

.Ldone:
    vzeroupper
    add     $72, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mm2, .-mm2
