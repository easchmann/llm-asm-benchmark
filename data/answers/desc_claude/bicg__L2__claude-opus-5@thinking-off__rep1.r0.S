    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r

bicg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     16(%rbp), %r15          # r pointer

    # ---- zero s[0..m-1] ----
    xor     %rax, %rax
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %rdi, %r10
    and     $-4, %r10               # m rounded down to multiple of 4
    je      .Lzs_tail
.Lzs_loop:
    vmovupd %ymm0, (%rcx,%rax,8)
    add     $4, %rax
    cmp     %r10, %rax
    jb      .Lzs_loop
.Lzs_tail:
    cmp     %rdi, %rax
    jae     .Lzs_done
.Lzs_t1:
    movq    $0, (%rcx,%rax,8)
    inc     %rax
    cmp     %rdi, %rax
    jb      .Lzs_t1
.Lzs_done:

    # ---- precompute loop bounds ----
    mov     %rdi, %r11
    and     $-4, %r11               # vector limit (multiple of 4)

    xor     %r12, %r12              # i = 0
    mov     %rdx, %r13              # row pointer = A

.Lrow_loop:
    # broadcast r[i]
    vbroadcastsd (%r15,%r12,8), %ymm3
    vxorpd  %ymm2, %ymm2, %ymm2     # q accumulator (4 lanes)
    vxorpd  %xmm4, %xmm4, %xmm4     # scalar tail accumulator
    xor     %rbx, %rbx              # j = 0

    cmp     $0, %r11
    je      .Lcol_tail

.Lcol_loop:
    vmovupd (%r13,%rbx,8), %ymm0        # A[i][j..j+3]
    vmovupd (%r9,%rbx,8), %ymm1         # p[j..j+3]
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2         # q accum

    vmovupd (%rcx,%rbx,8), %ymm5        # s[j..j+3]
    vmulpd  %ymm3, %ymm0, %ymm0         # A * r[i]
    vaddpd  %ymm0, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rbx,8)

    add     $4, %rbx
    cmp     %r11, %rbx
    jb      .Lcol_loop

.Lcol_tail:
    cmp     %rdi, %rbx
    jae     .Lcol_done
.Lcol_t1:
    vmovsd  (%r13,%rbx,8), %xmm0
    vmovsd  (%r9,%rbx,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4

    vmovsd  (%rcx,%rbx,8), %xmm5
    vmulsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%rbx,8)

    inc     %rbx
    cmp     %rdi, %rbx
    jb      .Lcol_t1
.Lcol_done:

    # horizontal sum of ymm2 + xmm4 -> q[i]
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r12,8)

    # advance row
    lea     (%r13,%rdi,8), %r13
    inc     %r12
    cmp     %rsi, %r12
    jb      .Lrow_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
