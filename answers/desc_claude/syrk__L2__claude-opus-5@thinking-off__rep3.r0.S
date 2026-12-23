    .text
    .globl  syrk
    .type   syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    # broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm14          # alpha (ymm)
    vbroadcastsd %xmm1, %ymm15          # beta  (ymm)
    vmovapd %xmm0, %xmm12               # alpha scalar
    vmovapd %xmm1, %xmm13               # beta  scalar

    mov     %rdi, %r8                   # n
    mov     %rsi, %r9                   # m
    mov     %rdx, %r10                  # C base
    mov     %rcx, %r11                  # A base

    xor     %r12, %r12                  # i = 0
    mov     %r10, %r13                  # &C[i][0]
    mov     %r11, %r14                  # &A[i][0]

.Li_loop:
    # ---------------------------------------------------------------
    # Step 1: scale C[i][0..i] by beta  (i+1 elements)
    # ---------------------------------------------------------------
    lea     1(%r12), %rax               # cnt = i+1
    xor     %rbx, %rbx                  # p = 0
    mov     %rax, %rdx
    and     $-4, %rdx                   # cnt4 = cnt & ~3
    test    %rdx, %rdx
    jz      .Lscale_tail

.Lscale_v:
    vmulpd  (%r13,%rbx,8), %ymm15, %ymm0
    vmovupd %ymm0, (%r13,%rbx,8)
    add     $4, %rbx
    cmp     %rdx, %rbx
    jb      .Lscale_v

.Lscale_tail:
    cmp     %rax, %rbx
    jae     .Lscale_done
.Lscale_t1:
    vmulsd  (%r13,%rbx,8), %xmm13, %xmm0
    vmovsd  %xmm0, (%r13,%rbx,8)
    inc     %rbx
    cmp     %rax, %rbx
    jb      .Lscale_t1
.Lscale_done:

    # ---------------------------------------------------------------
    # Step 2: for j = 0..i : C[i][j] += alpha * dot(A[i][:], A[j][:])
    # process two j at a time
    # ---------------------------------------------------------------
    xor     %rbx, %rbx                  # j = 0
    mov     %r11, %r15                  # &A[j][0]

    lea     1(%r12), %rax               # jcount = i+1
    mov     %rax, %rcx
    and     $-2, %rcx                   # pairs limit
    test    %rcx, %rcx
    jz      .Lj_tail

.Lj_pair:
    # row pointers: A[i] = r14, A[j] = r15, A[j+1] = r15 + m*8
    mov     %r9, %rdx
    shl     $3, %rdx                    # m*8
    lea     (%r15,%rdx), %rsi           # &A[j+1][0]

    vxorpd  %ymm0, %ymm0, %ymm0         # acc0 (j)
    vxorpd  %ymm1, %ymm1, %ymm1         # acc1 (j+1)
    vxorpd  %ymm2, %ymm2, %ymm2         # acc0b
    vxorpd  %ymm3, %ymm3, %ymm3         # acc1b

    xor     %rdx, %rdx                  # k = 0
    mov     %r9, %rax
    and     $-8, %rax                   # k8 limit
    test    %rax, %rax
    jz      .Lp_k4

.Lp_k8:
    vmovupd (%r14,%rdx,8), %ymm4
    vmovupd 32(%r14,%rdx,8), %ymm5
    vmovupd (%r15,%rdx,8), %ymm6
    vmovupd 32(%r15,%rdx,8), %ymm7
    vmovupd (%rsi,%rdx,8), %ymm8
    vmovupd 32(%rsi,%rdx,8), %ymm9
    vfmadd231pd %ymm4, %ymm6, %ymm0
    vfmadd231pd %ymm5, %ymm7, %ymm2
    vfmadd231pd %ymm4, %ymm8, %ymm1
    vfmadd231pd %ymm5, %ymm9, %ymm3
    add     $8, %rdx
    cmp     %rax, %rdx
    jb      .Lp_k8

.Lp_k4:
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1

    mov     %r9, %rax
    and     $-4, %rax
    cmp     %rax, %rdx
    jae     .Lp_k1
.Lp_k4l:
    vmovupd (%r14,%rdx,8), %ymm4
    vmovupd (%r15,%rdx,8), %ymm6
    vmovupd (%rsi,%rdx,8), %ymm8
    vfmadd231pd %ymm4, %ymm6, %ymm0
    vfmadd231pd %ymm4, %ymm8, %ymm1
    add     $4, %rdx
    cmp     %rax, %rdx
    jb      .Lp_k4l

.Lp_k1:
    # horizontal reduce ymm0 -> xmm10, ymm1 -> xmm11
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm10
    vunpckhpd %xmm10, %xmm10, %xmm4
    vaddsd  %xmm4, %xmm10, %xmm10

    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm11
    vunpckhpd %xmm11, %xmm11, %xmm5
    vaddsd  %xmm5, %xmm11, %xmm11

    cmp     %r9, %rdx
    jae     .Lp_store
.Lp_k1l:
    vmovsd  (%r14,%rdx,8), %xmm4
    vmovsd  (%r15,%rdx,8), %xmm6
    vmovsd  (%rsi,%rdx,8), %xmm8
    vfmadd231sd %xmm4, %xmm6, %xmm10
    vfmadd231sd %xmm4, %xmm8, %xmm11
    inc     %rdx
    cmp     %r9, %rdx
    jb      .Lp_k1l

.Lp_store:
    vmovsd  (%r13,%rbx,8), %xmm4
    vfmadd231sd %xmm12, %xmm10, %xmm4
    vmovsd  %xmm4, (%r13,%rbx,8)

    vmovsd  8(%r13,%rbx,8), %xmm5
    vfmadd231sd %xmm12, %xmm11, %xmm5
    vmovsd  %xmm5, 8(%r13,%rbx,8)

    # advance j by 2
    add     $2, %rbx
    mov     %r9, %rdx
    shl     $4, %rdx                    # 2*m*8
    add     %rdx, %r15

    lea     1(%r12), %rax
    mov     %rax, %rcx
    and     $-2, %rcx
    cmp     %rcx, %rbx
    jb      .Lj_pair

.Lj_tail:
    lea     1(%r12), %rax               # jcount
    cmp     %rax, %rbx
    jae     .Lj_done

    # single j = rbx
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm2, %ymm2, %ymm2
    xor     %rdx, %rdx
    mov     %r9, %rax
    and     $-8, %rax
    test    %rax, %rax
    jz      .Ls_k4

.Ls_k8:
    vmovupd (%r14,%rdx,8), %ymm4
    vmovupd 32(%r14,%rdx,8), %ymm5
    vmovupd (%r15,%rdx,8), %ymm6
    vmovupd 32(%r15,%rdx,8), %ymm7
    vfmadd231pd %ymm4, %ymm6, %ymm0
    vfmadd231pd %ymm5, %ymm7, %ymm2
    add     $8, %rdx
    cmp     %rax, %rdx
    jb      .Ls_k8

.Ls_k4:
    vaddpd  %ymm2, %ymm0, %ymm0
    mov     %r9, %rax
    and     $-4, %rax
    cmp     %rax, %rdx
    jae     .Ls_k1
.Ls_k4l:
    vmovupd (%r14,%rdx,8), %ymm4
    vmovupd (%r15,%rdx,8), %ymm6
    vfmadd231pd %ymm4, %ymm6, %ymm0
    add     $4, %rdx
    cmp     %rax, %rdx
    jb      .Ls_k4l

.Ls_k1:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm10
    vunpckhpd %xmm10, %xmm10, %xmm4
    vaddsd  %xmm4, %xmm10, %xmm10

    cmp     %r9, %rdx
    jae     .Ls_store
.Ls_k1l:
    vmovsd  (%r14,%rdx,8), %xmm4
    vmovsd  (%r15,%rdx,8), %xmm6
    vfmadd231sd %xmm4, %xmm6, %xmm10
    inc     %rdx
    cmp     %r9, %rdx
    jb      .Ls_k1l

.Ls_store:
    vmovsd  (%r13,%rbx,8), %xmm4
    vfmadd231sd %xmm12, %xmm10, %xmm4
    vmovsd  %xmm4, (%r13,%rbx,8)

.Lj_done:
    # advance i
    inc     %r12
    mov     %r8, %rax
    shl     $3, %rax                    # n*8
    add     %rax, %r13                  # C row stride
    mov     %r9, %rax
    shl     $3, %rax                    # m*8
    add     %rax, %r14                  # A row stride
    cmp     %r8, %r12
    jb      .Li_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
