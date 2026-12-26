    .text
    .globl  mm2
    .type   mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# SysV args: rdi=ni  rsi=nj  rdx=nk  rcx=nl
#            xmm0=alpha  xmm1=beta  r8=tmp  r9=A
#            stack: B, C, D

mm2:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     56(%rsp), %r10          # B
    mov     64(%rsp), %r11          # C
    mov     72(%rsp), %rbx          # D

    vbroadcastsd %xmm0, %ymm6       # ymm6 = alpha (all lanes)
    vbroadcastsd %xmm1, %ymm7       # ymm7 = beta  (all lanes)

    mov     %rsi, %rbp
    and     $-4, %rbp               # nj rounded down to a multiple of 4

# ---------------- Part 1: tmp = alpha * A * B ----------------
    xor     %r12, %r12              # i = 0
.Lp1_i:
    mov     %r12, %rax
    imul    %rsi, %rax
    lea     (%r8,%rax,8), %r13      # r13 = tmp + i*nj  (row pointer)

    # zero tmp[i][0..nj)
    vxorpd  %ymm4, %ymm4, %ymm4
    xor     %rax, %rax              # j = 0
.Lp1_zvec:
    cmp     %rbp, %rax
    jge     .Lp1_zscal
    vmovupd %ymm4, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Lp1_zvec
.Lp1_zscal:
    cmp     %rsi, %rax
    jge     .Lp1_zdone
    vmovsd  %xmm4, (%r13,%rax,8)
    inc     %rax
    jmp     .Lp1_zscal
.Lp1_zdone:

    xor     %r14, %r14              # k = 0
    mov     %r10, %r15              # r15 = B row pointer (starts at B)
.Lp1_k:
    mov     %r12, %rax
    imul    %rdx, %rax
    add     %r14, %rax              # rax = i*nk + k
    vbroadcastsd (%r9,%rax,8), %ymm5
    vmulpd  %ymm6, %ymm5, %ymm5     # ymm5 = alpha * A[i][k] (all lanes)

    xor     %rax, %rax              # j = 0
.Lp1_jvec:
    cmp     %rbp, %rax
    jge     .Lp1_jscal
    vmovupd (%r15,%rax,8), %ymm0    # B[k][j..j+3]
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd (%r13,%rax,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Lp1_jvec
.Lp1_jscal:
    cmp     %rsi, %rax
    jge     .Lp1_jdone
    vmovsd  (%r15,%rax,8), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  (%r13,%rax,8), %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    inc     %rax
    jmp     .Lp1_jscal
.Lp1_jdone:
    lea     (%r15,%rsi,8), %r15     # advance B row pointer by nj
    inc     %r14
    cmp     %rdx, %r14
    jl      .Lp1_k

    inc     %r12
    cmp     %rdi, %r12
    jl      .Lp1_i

# ---------------- Part 2: D = beta * D + tmp * C ----------------
    mov     %rcx, %rbp
    and     $-4, %rbp               # nl rounded down to a multiple of 4

    xor     %r12, %r12              # i = 0
.Lp2_i:
    mov     %r12, %rax
    imul    %rcx, %rax
    lea     (%rbx,%rax,8), %r13     # r13 = D + i*nl (row pointer)

    # D[i][0..nl) *= beta
    xor     %rax, %rax              # j = 0
.Lp2_svec:
    cmp     %rbp, %rax
    jge     .Lp2_sscal
    vmovupd (%r13,%rax,8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Lp2_svec
.Lp2_sscal:
    cmp     %rcx, %rax
    jge     .Lp2_sdone
    vmovsd  (%r13,%rax,8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)
    inc     %rax
    jmp     .Lp2_sscal
.Lp2_sdone:

    xor     %r14, %r14              # k = 0
    mov     %r11, %r15              # r15 = C row pointer (starts at C)
.Lp2_k:
    mov     %r12, %rax
    imul    %rsi, %rax
    add     %r14, %rax              # rax = i*nj + k
    vbroadcastsd (%r8,%rax,8), %ymm5  # ymm5 = tmp[i][k] (all lanes)

    xor     %rax, %rax              # j = 0
.Lp2_jvec:
    cmp     %rbp, %rax
    jge     .Lp2_jscal
    vmovupd (%r15,%rax,8), %ymm0    # C[k][j..j+3]
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd (%r13,%rax,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Lp2_jvec
.Lp2_jscal:
    cmp     %rcx, %rax
    jge     .Lp2_jdone
    vmovsd  (%r15,%rax,8), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  (%r13,%rax,8), %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    inc     %rax
    jmp     .Lp2_jscal
.Lp2_jdone:
    lea     (%r15,%rcx,8), %r15     # advance C row pointer by nl
    inc     %r14
    cmp     %rsi, %r14
    jl      .Lp2_k

    inc     %r12
    cmp     %rdi, %r12
    jl      .Lp2_i

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
