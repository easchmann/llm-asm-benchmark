    .text
    .globl mm2
    .type  mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Step 1: tmp = alpha * (A * B)
# Step 2: D   = beta * D + tmp * C
#
# Register usage:
#   r8  = tmp base   (arg, kept)
#   r9  = A base     (arg, kept)
#   r10 = B base
#   r11 = C base
#   r12/r13/r14/r15/rbx/rax/rcx/rdx/rsi/rdi = scratch/loop
#   xmm0 = alpha, xmm1 = beta (preserved across both phases)
mm2:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $56, %rsp

    /* Save sizes and D pointer */
    mov  %rdi, (%rsp)          # ni
    mov  %rsi, 8(%rsp)         # nj
    mov  %rdx, 16(%rsp)        # nk
    mov  %rcx, 24(%rsp)        # nl
    mov  16(%rbp), %r10        # B
    mov  24(%rbp), %r11        # C
    mov  32(%rbp), %rax        # D
    mov  %rax, 48(%rsp)        # D

    /* ================= Phase 1: tmp = alpha * (A*B) ================= */
    mov  (%rsp), %r14          # i counter = ni
    mov  8(%rsp), %r15         # nj
    mov  16(%rsp), %rbx        # nk
    mov  %r8, %r12             # tmp row pointer
    mov  %r9, %r13             # A row pointer
.Li1:
    /* zero tmp row */
    vxorps %xmm5, %xmm5, %xmm5
    mov  %r12, %rdi
    mov  %r15, %rsi
.Lz1:
    cmp  $4, %rsi
    jl   .Lz1r
    vmovups %xmm5, (%rdi)
    add  $16, %rdi
    sub  $4, %rsi
    jmp  .Lz1
.Lz1r:
    test %rsi, %rsi
    jz   .Lz1e
    vmovsd %xmm5, (%rdi)
    add  $8, %rdi
    dec  %rsi
    jnz  .Lz1r
.Lz1e:
    mov  %rbx, %rdx            # k = nk
    mov  %r10, %rax            # B row pointer
.Lk1:
    /* a = alpha * A[i][k], broadcast */
    vmulsd (%r13), %xmm0, %xmm4
    add  $8, %r13
    vbroadcastsd %xmm4, %xmm4
    mov  %r12, %rdi
    mov  %r15, %rsi
.Lj1:
    cmp  $4, %rsi
    jl   .Lj1r
    vmovups (%rdi), %xmm2       # tmp accumulators
    vmovups (%rax), %xmm3       # B[k][j..j+3]
    vfmadd213pd %xmm3, %xmm4, %xmm2
    vmovups %xmm2, (%rdi)
    add  $16, %rdi
    add  $16, %rax
    sub  $4, %rsi
    jmp  .Lj1
.Lj1r:
    test %rsi, %rsi
    jz   .Lk1e
    vmovsd (%rax), %xmm3
    vmovsd (%rdi), %xmm2
    vfmadd213pd %xmm3, %xmm4, %xmm2
    vmovsd %xmm2, (%rdi)
    add  $8, %rax
    add  $8, %rdi
    dec  %rsi
    jnz  .Lj1r
.Lk1e:
    dec  %rdx
    jnz  .Lk1
    lea  (%r12,%r15,8), %r12    # next tmp row
    dec  %r14
    jnz  .Li1

    /* ================= Phase 2: D = beta*D + tmp*C ================= */
    mov  (%rsp), %r14           # i counter = ni
    mov  24(%rsp), %r15         # nl
    mov  8(%rsp), %rbx          # nj
    mov  48(%rsp), %r12         # D row pointer
    mov  %r8, %r13              # tmp row pointer
.Li2:
    /* D[i][*] *= beta */
    mov  %r12, %rdi
    mov  %r15, %rsi
.Ls2:
    cmp  $4, %rsi
    jl   .Ls2r
    vmovups (%rdi), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vmovups %xmm2, (%rdi)
    add  $16, %rdi
    sub  $4, %rsi
    jmp  .Ls2
.Ls2r:
    test %rsi, %rsi
    jz   .Ls2e
    vmovsd (%rdi), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi)
    add  $8, %rdi
    dec  %rsi
    jnz  .Ls2r
.Ls2e:
    mov  %rbx, %rdx             # j = nj
    mov  %r11, %rax             # C row pointer
.Lj2:
    vbroadcastsd (%r13), %xmm4  # t = tmp[i][j]
    add  $8, %r13
    mov  %r12, %rdi
    mov  %r15, %rsi
.Ll2:
    cmp  $4, %rsi
    jl   .Ll2r
    vmovups (%rdi), %xmm2       # D[i][l..l+3]
    vmovups (%rax), %xmm3       # C[j][l..l+3]
    vfmadd213pd %xmm3, %xmm4, %xmm2
    vmovups %xmm2, (%rdi)
    add  $16, %rdi
    add  $16, %rax
    sub  $4, %rsi
    jmp  .Ll2
.Ll2r:
    test %rsi, %rsi
    jz   .Ll2e
    vmovsd (%rax), %xmm3
    vmovsd (%rdi), %xmm2
    vfmadd213pd %xmm3, %xmm4, %xmm2
    vmovsd %xmm2, (%rdi)
    add  $8, %rax
    add  $8, %rdi
    dec  %rsi
    jnz  .Ll2r
.Ll2e:
    dec  %rdx
    jnz  .Lj2
    lea  (%r12,%r15,8), %r12    # next D row
    dec  %r14
    jnz  .Li2

    add  $56, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size mm2, .-mm2
