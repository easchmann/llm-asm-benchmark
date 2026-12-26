    .text
    .globl  syrk
    .type   syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
# C[i][j] = beta*C[i][j] + alpha*sum_k A[i][k]*A[j][k]   for j <= i

syrk:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $80, %rsp

    # locals are placed well below the saved registers:
    #   -48(%rbp) : n
    #   -56(%rbp) : A base
    #   -64(%rbp) : quad bound (i+1 rounded down to 4)
    #   -72(%rbp) : count = i+1

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    mov     %rdi, -48(%rbp)             # n
    mov     %rcx, -56(%rbp)             # A base

    vbroadcastsd %xmm0, %ymm14          # alpha
    vbroadcastsd %xmm1, %ymm15          # beta

    lea     0(,%rdi,8), %r12            # n*8
    lea     0(,%rsi,8), %r13            # m*8

    mov     %rdx, %rdi                  # C + i*n*8
    mov     %rcx, %rsi                  # A + i*m*8
    xor     %rbx, %rbx                  # i = 0

#---------------------------------------------------------------- i loop
.Li_loop:
    lea     1(%rbx), %rcx               # count = i+1
    mov     %rcx, -72(%rbp)
    mov     %rcx, %rdx
    and     $-4, %rdx                   # quad bound
    mov     %rdx, -64(%rbp)

    #------------------------------------------- C[i][0..i] *= beta
    mov     %rdi, %rax
    test    %rdx, %rdx
    jz      .Lbeta_tail
    mov     %rdx, %r8
.Lbeta_v:
    vmulpd  (%rax), %ymm15, %ymm0
    vmovupd %ymm0, (%rax)
    add     $32, %rax
    sub     $4, %r8
    jnz     .Lbeta_v
.Lbeta_tail:
    sub     %rdx, %rcx
    jz      .Lbeta_end
.Lbeta_s:
    vmulsd  (%rax), %xmm15, %xmm0
    vmovsd  %xmm0, (%rax)
    add     $8, %rax
    dec     %rcx
    jnz     .Lbeta_s
.Lbeta_end:

    xor     %r14, %r14                  # j = 0
    mov     -56(%rbp), %r15             # A + j*m*8
    cmpq    $0, -64(%rbp)
    je      .Lj_rem_chk

#---------------------------------------------------------- 4 columns of C
.Lj_quad:
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    vxorpd  %xmm10, %xmm10, %xmm10      # scalar-tail accumulators
    vxorpd  %xmm11, %xmm11, %xmm11
    vxorpd  %xmm12, %xmm12, %xmm12
    vxorpd  %xmm13, %xmm13, %xmm13

    mov     %rsi, %rax                  # A row i
    mov     %r15, %r8                   # A row j
    lea     (%r15,%r13), %r9            # A row j+1
    lea     (%r9,%r13), %r10            # A row j+2
    lea     (%r10,%r13), %r11           # A row j+3

    mov     %r13, %rcx                  # bytes left
    mov     %rcx, %rdx
    shr     $6, %rdx                    # #iters of 8 doubles
    jz      .Lq_t4
.Lq_k8:
    vmovupd (%rax), %ymm8
    vmovupd 32(%rax), %ymm9
    vfmadd231pd (%r8), %ymm8, %ymm0
    vfmadd231pd 32(%r8), %ymm9, %ymm4
    vfmadd231pd (%r9), %ymm8, %ymm1
    vfmadd231pd 32(%r9), %ymm9, %ymm5
    vfmadd231pd (%r10), %ymm8, %ymm2
    vfmadd231pd 32(%r10), %ymm9, %ymm6
    vfmadd231pd (%r11), %ymm8, %ymm3
    vfmadd231pd 32(%r11), %ymm9, %ymm7
    add     $64, %rax
    add     $64, %r8
    add     $64, %r9
    add     $64, %r10
    add     $64, %r11
    dec     %rdx
    jnz     .Lq_k8

.Lq_t4:
    and     $63, %rcx
    cmp     $32, %rcx
    jb      .Lq_t1
    vmovupd (%rax), %ymm8
    vfmadd231pd (%r8), %ymm8, %ymm0
    vfmadd231pd (%r9), %ymm8, %ymm1
    vfmadd231pd (%r10), %ymm8, %ymm2
    vfmadd231pd (%r11), %ymm8, %ymm3
    add     $32, %rax
    add     $32, %r8
    add     $32, %r9
    add     $32, %r10
    add     $32, %r11
    sub     $32, %rcx
.Lq_t1:
    test    %rcx, %rcx
    jz      .Lq_red
.Lq_ks:
    vmovsd  (%rax), %xmm8
    vfmadd231sd (%r8), %xmm8, %xmm10
    vfmadd231sd (%r9), %xmm8, %xmm11
    vfmadd231sd (%r10), %xmm8, %xmm12
    vfmadd231sd (%r11), %xmm8, %xmm13
    add     $8, %rax
    add     $8, %r8
    add     $8, %r9
    add     $8, %r10
    add     $8, %r11
    sub     $8, %rcx
    jnz     .Lq_ks

.Lq_red:
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    vunpcklpd %ymm1, %ymm0, %ymm4
    vunpckhpd %ymm1, %ymm0, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4         # [a01,b01,a23,b23]
    vunpcklpd %ymm3, %ymm2, %ymm6
    vunpckhpd %ymm3, %ymm2, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6         # [c01,d01,c23,d23]
    vperm2f128 $0x20, %ymm6, %ymm4, %ymm8
    vperm2f128 $0x31, %ymm6, %ymm4, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm0         # [A,B,C,D]

    vunpcklpd %xmm11, %xmm10, %xmm10
    vunpcklpd %xmm13, %xmm12, %xmm12
    vinsertf128 $1, %xmm12, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm0, %ymm0

    lea     (%rdi,%r14,8), %rax
    vmovupd (%rax), %ymm1
    vfmadd231pd %ymm14, %ymm0, %ymm1
    vmovupd %ymm1, (%rax)

    add     $4, %r14
    lea     (%r13,%r13), %rax
    add     %rax, %r15
    add     %rax, %r15
    cmp     -64(%rbp), %r14
    jb      .Lj_quad

#---------------------------------------------------------- leftover columns
.Lj_rem_chk:
    mov     -72(%rbp), %rax
    cmp     %rax, %r14
    jae     .Lj_end

.Lj_single:
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm10, %xmm10, %xmm10

    mov     %rsi, %rax
    mov     %r15, %r8
    mov     %r13, %rcx
    mov     %rcx, %rdx
    shr     $6, %rdx
    jz      .Ls_t4
.Ls_k8:
    vmovupd (%rax), %ymm8
    vmovupd 32(%rax), %ymm9
    vfmadd231pd (%r8), %ymm8, %ymm0
    vfmadd231pd 32(%r8), %ymm9, %ymm1
    add     $64, %rax
    add     $64, %r8
    dec     %rdx
    jnz     .Ls_k8
.Ls_t4:
    and     $63, %rcx
    cmp     $32, %rcx
    jb      .Ls_t1
    vmovupd (%rax), %ymm8
    vfmadd231pd (%r8), %ymm8, %ymm0
    add     $32, %rax
    add     $32, %r8
    sub     $32, %rcx
.Ls_t1:
    test    %rcx, %rcx
    jz      .Ls_red
.Ls_ks:
    vmovsd  (%rax), %xmm8
    vfmadd231sd (%r8), %xmm8, %xmm10
    add     $8, %rax
    add     $8, %r8
    sub     $8, %rcx
    jnz     .Ls_ks
.Ls_red:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm10, %xmm0, %xmm0

    lea     (%rdi,%r14,8), %rax
    vmovsd  (%rax), %xmm1
    vfmadd231sd %xmm14, %xmm0, %xmm1
    vmovsd  %xmm1, (%rax)

    inc     %r14
    add     %r13, %r15
    cmp     -72(%rbp), %r14
    jb      .Lj_single

.Lj_end:
    add     %r12, %rdi
    add     %r13, %rsi
    inc     %rbx
    cmp     -48(%rbp), %rbx
    jb      .Li_loop

.Ldone:
    vzeroupper
    add     $80, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   syrk, .-syrk
