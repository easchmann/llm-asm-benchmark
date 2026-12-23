# syrk: C(i,j) = beta*C(i,j) + alpha * dot(A_row_i, A_row_j) for j <= i
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# n in rdi, m in rsi, alpha in xmm0, beta in xmm1, C in rdx, A in rcx
# GNU as, AT&T syntax, System V ABI, x86-64 Linux. AVX (no AVX-512, no FMA).

    .text
    .globl syrk
    .type  syrk, @function
syrk:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $24, %rsp                    # stack home for alpha/beta

    movsd   %xmm1, (%rsp)                # beta
    movsd   %xmm0, 8(%rsp)               # alpha

    mov     %rdi, %r12                   # r12 = n
    mov     %rsi, %r13                   # r13 = m
    mov     %rdx, %r14                   # r14 = C
    mov     %rcx, %r15                   # r15 = A

    mov     %r12, %rsi
    shl     $3, %rsi                     # rsi = byte stride of C rows = n*8
    mov     %r13, %r11
    shl     $3, %r11                     # r11 = byte stride of A rows = m*8

    mov     %r14, %r8                    # r8 = current C row start (Ci)
    mov     %r15, %r9                    # r9 = current A row i start (Ai)
    xor     %ebx, %ebx                   # rbx = i = 0

    vbroadcastsd (%rsp), %ymm14          # ymm14 = beta broadcast (4 lanes)
    vmovsd  8(%rsp), %xmm15              # xmm15 lane 0 = alpha

.Li_loop:
    cmp     %r12, %rbx
    jge     .Ldone

    # ---------------- Phase A: scale C row i's lower triangle by beta --------------
    # row length L = i+1 doubles; rbp = end = Ci + (i+1)*8
    lea     (%r8,%rbx,8), %rbp           # Ci + i*8
    add     $8, %rbp                     # rbp = Ci + (i+1)*8
    mov     %r8, %r10
    lea     -24(%rbp), %rax              # vector limit: p < end-24  <=> end-p >= 32
.Lscale_vec:
    cmp     %rax, %r10
    jae     .Lscale_mid
    vmovupd (%r10), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r10)
    add     $32, %r10
    jmp     .Lscale_vec
.Lscale_mid:
    lea     -8(%rbp), %rax               # 2-lane tail: p < end-8 <=> end-p >= 16
    cmp     %rax, %r10
    jae     .Lscale_scalar
    vmovupd (%r10), %xmm0
    vmulpd  %xmm14, %xmm0, %xmm0         # low 128 bits of ymm14 = [beta, beta]
    vmovupd %xmm0, (%r10)
    add     $16, %r10
.Lscale_scalar:
    cmp     %rbp, %r10
    jae     .LphaseB
    vmovsd  (%r10), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)
    add     $8, %r10
    jmp     .Lscale_scalar

    # ---------------- Phase B: for j = 0..i, C(i,j) += alpha * dot(row i, row j) ----
.LphaseB:
    mov     %r8, %r10                    # r10 = &C(i,0)
    mov     %r15, %rax                   # pb = A + j*m*8, starts at row 0;
                                         # it advances by r11 (m*8) exactly once
                                         # per j iteration, since the k loop below
                                         # consumes exactly m doubles (m*8 bytes)
                                         # of A row j every time.
.Lj_loop:
    cmp     %rbp, %r10
    jae     .Lnext_i
    mov     %r9, %rdi                    # row i pointer, reset per j
    mov     %r13, %rcx                   # rcx = k count = m
    vxorpd  %ymm1, %ymm1, %ymm1          # acc1
    vxorpd  %ymm2, %ymm2, %ymm2          # acc2
.Lk_vec8:
    cmp     $8, %rcx
    jl      .Lk_vec4
    vmovupd (%rdi), %ymm0
    vmulpd  (%rax), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd 32(%rdi), %ymm0
    vmulpd  32(%rax), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    add     $64, %rdi
    add     $64, %rax
    sub     $8, %rcx
    jmp     .Lk_vec8
.Lk_vec4:
    cmp     $4, %rcx
    jl      .Lk_scalar
    vmovupd (%rdi), %ymm0
    vmulpd  (%rax), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    add     $32, %rdi
    add     $32, %rax
    sub     $4, %rcx
.Lk_scalar:
    test    %rcx, %rcx
    jz      .Lreduce
    vmovsd  (%rdi), %xmm0
    vmulsd  (%rax), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    add     $8, %rdi
    add     $8, %rax
    dec     %rcx
    jmp     .Lk_scalar
.Lreduce:
    # horizontal reduce ymm1+ymm2 -> scalar
    vaddpd       %ymm2, %ymm1, %ymm1     # partial sums combined
    vextractf128 $1, %ymm1, %xmm3        # high pair
    vaddpd       %xmm1, %xmm3, %xmm3     # [S0, S1] = [lanes 0+2, lanes 1+3]
    vunpckhpd    %xmm3, %xmm3, %xmm4     # xmm4 = [S1, S1]
    vaddsd       %xmm4, %xmm3, %xmm3     # xmm3 lane0 = S0 + S1 = dot product
    vmulsd       %xmm15, %xmm3, %xmm3    # * alpha
    vaddsd       (%r10), %xmm3, %xmm3    # + beta*C(i,j) (already scaled in Phase A)
    vmovsd       %xmm3, (%r10)
    add          $8, %r10
    # rax currently = A + j*m*8 + m*8 = A + (j+1)*m*8 = base of A row j+1
    jmp          .Lj_loop

.Lnext_i:
    add     %rsi, %r8                    # next C row
    add     %r11, %r9                    # next A row i
    inc     %rbx
    jmp     .Li_loop

.Ldone:
    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size syrk, .-syrk
