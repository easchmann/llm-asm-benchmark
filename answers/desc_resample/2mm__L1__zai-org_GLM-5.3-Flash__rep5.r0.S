# mm2.S
#
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
#   tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]          (tmp is ni x nj)
#   D[i][j]   = beta*D[i][j] + sum_k tmp[i][k]*C[k][j] (D is ni x nl)
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX (256-bit vector paths) plus the AVX2 vbroadcastsd (memory form).
# No FMA3, no AVX-512, no external calls.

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
    push  %r15                      # rsp = rbp - 48, 16-byte aligned

    # Save spillable arguments / constants.
    vmovsd %xmm0, -8(%rbp)          # alpha
    vmovsd %xmm1, -16(%rbp)         # beta
    mov    %rdi, -24(%rbp)          # ni (needed again in phase 2)

    # Register map for phase 1:
    #   rdi = ni counter (counts down)
    #   rsi = nj (constant)
    #   rdx = nk (constant)
    #   r14 = nl (constant, kept through phase 2)
    #   r13 = tmp base (constant)
    #   r10 = tmp running row pointer
    #   r11 = A running row pointer
    #   r8  = B base
    #   scratch: rax, rbx, rcx, r9, r12, r15
    mov    %rcx, %r14               # nl
    mov    %r8,  %r13               # tmp base
    mov    %r8,  %r10               # tmp -> first row
    mov    %r9,  %r11               # A  -> first row
    mov    16(%rbp), %r8            # B base (first stack argument)

    vbroadcastsd -8(%rbp), %ymm7    # ymm7 = {alpha x4}

    # ---------------- phase 1: tmp = alpha * (A * B) ----------------
.Li1:
    # Zero the current tmp row (full 8-double blocks, then scalar tail).
    vpxor %ymm0, %ymm0, %ymm0
    mov   %r10, %rbx                # row pointer
    mov   %rsi, %rax
    and   $7, %rax                 # tail count
    mov   %rsi, %r15
    and   $-8, %r15                # full-block count
    jz    .Lz1t
    shr   $3, %r15
.Lz1v:
    vmovupd %ymm0, (%rbx)
    add   $64, %rbx
    dec   %r15
    jnz   .Lz1v
.Lz1t:
    test  %rax, %rax
    jz    .Lz1d
.Lz1s:
    vmovsd %xmm0, (%rbx)
    add   $8, %rbx
    dec   %rax
    jnz   .Lz1s
.Lz1d:
    # For each k: tmp_row[0..nj) += (alpha*A[i][k]) * B[k][0..nj)
    mov   %r8, %r12                 # B running row pointer (starts at B)
    mov   %rdx, %rcx                # k counter = nk
.Lk1:
    vbroadcastsd (%r11), %ymm6      # A[i][k] in all lanes
    vmulpd %ymm7, %ymm6, %ymm6      # ymm6 = alpha * A[i][k] broadcast

    mov   %r10, %rbx                # tmp column pointer
    mov   %r12, %r9                 # B column pointer (B row k)
    mov   %rsi, %rax
    and   $7, %rax                 # tail count
    mov   %rsi, %r15
    and   $-8, %r15
    jz    .Lv1t
    shr   $3, %r15
.Lv1:
    vmovupd (%rbx), %ymm0
    vmulpd (%r9), %ymm6, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx)
    add   $64, %rbx
    add   $64, %r9
    dec   %r15
    jnz   .Lv1
.Lv1t:
    test  %rax, %rax
    jz    .Lk1n
.Lv1s:
    vmovsd (%rbx), %xmm0
    vmulsd (%r9), %xmm6, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rbx)
    add   $8, %rbx
    add   $8, %r9
    dec   %rax
    jnz   .Lv1s
.Lk1n:
    add   $8, %r11                              # next A element (next row auto)
    lea   (%r12,%rsi,8), %r12                   # next B row
    dec   %rcx
    jnz   .Lk1
    lea   (%r10,%rsi,8), %r10                   # next tmp row
    dec   %rdi
    jnz   .Li1

    # ---------------- phase 2: D = beta*D + tmp*C ----------------
    vbroadcastsd -16(%rbp), %ymm4    # ymm4 = {beta x4}
    mov    -24(%rbp), %rdi           # ni
    mov    %r13, %r10                # tmp pointer, runs linearly over ni*nj
    mov    24(%rbp), %r9             # C base
    mov    32(%rbp), %r8             # D base (D running row pointer)

    #   rdi = ni counter
    #   rsi = nj (constant, k counter per row)
    #   r14 = nl (constant)
    #   r8  = D running row pointer
    #   r9  = C base
    #   r12 = C running row pointer
    #   r10 = tmp running element pointer (linear)
    #   scratch: rax, rbx, rcx, r13, r15
.Li2:
    # Multiply the current D row by beta.
    mov   %r8, %rbx                 # D column pointer
    mov   %r14, %rax
    and   $7, %rax
    mov   %r14, %r15
    and   $-8, %r15
    jz    .Lb2t
    shr   $3, %r15
.Lb2v:
    vmulpd %ymm4, (%rbx), %ymm0
    vmovupd %ymm0, (%rbx)
    add   $64, %rbx
    dec   %r15
    jnz   .Lb2v
.Lb2t:
    test  %rax, %rax
    jz    .Lb2d
.Lb2s:
    vmulsd %xmm4, (%rbx), %xmm0
    vmovsd %xmm0, (%rbx)
    add   $8, %rbx
    dec   %rax
    jnz   .Lb2s
.Lb2d:
    # For each k: D_row[0..nl) += tmp[i][k] * C[k][0..nl)
    mov   %rsi, %rcx                # k counter = nj
    mov   %r9, %r12                 # C running row pointer (starts at C)
.Lk2:
    vbroadcastsd (%r10), %ymm5      # tmp[i][k] in all lanes (already has alpha)

    mov   %r8, %rbx                 # D column pointer
    mov   %r12, %r13                # C column pointer (C row k)
    mov   %r14, %rax
    and   $7, %rax
    mov   %r14, %r15
    and   $-8, %r15
    jz    .Lc2t
    shr   $3, %r15
.Lc2v:
    vmovupd (%rbx), %ymm0
    vmulpd (%r13), %ymm5, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx)
    add   $64, %rbx
    add   $64, %r13
    dec   %r15
    jnz   .Lc2v
.Lc2t:
    test  %rax, %rax
    jz    .Lk2n
.Lc2s:
    vmovsd (%rbx), %xmm0
    vmulsd (%r13), %xmm5, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rbx)
    add   $8, %rbx
    add   $8, %r13
    dec   %rax
    jnz   .Lc2s
.Lk2n:
    add   $8, %r10                  # next tmp element (next row automatic)
    lea   (%r12,%r14,8), %r12       # next C row
    dec   %rcx
    jnz   .Lk2
    lea   (%r8,%r14,8), %r8         # next D row
    dec   %rdi
    jnz   .Li2

    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbx
    pop   %rbp
    ret
    .size mm2, .-mm2
