    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# rdi = ni, rsi = nj, rdx = nk, rcx = nl
# xmm0 = alpha, xmm1 = beta
# r8  = tmp
# r9  = A
# [rbp+16] = B   (after push rbp)
# [rbp+24] = C
# [rbp+32] = D

mm2:
    push    %rbp
    mov     %rsp, %rbp
    sub     $160, %rsp              # locals: -8(%rbp) .. -96(%rbp), extra pad
    mov     %rbx, -104(%rbp)
    mov     %r12, -112(%rbp)
    mov     %r13, -120(%rbp)
    mov     %r14, -128(%rbp)
    mov     %r15, -136(%rbp)

    # Save scalar args in stack slots
    mov     %rdi, -8(%rbp)          # ni
    mov     %rsi, -16(%rbp)         # nj
    mov     %rdx, -24(%rbp)         # nk
    mov     %rcx, -32(%rbp)         # nl
    mov     %r8,  -40(%rbp)         # tmp
    mov     %r9,  -48(%rbp)         # A
    mov     16(%rbp), %rax
    mov     %rax, -56(%rbp)         # B
    mov     24(%rbp), %rax
    mov     %rax, -64(%rbp)         # C
    mov     32(%rbp), %rax
    mov     %rax, -72(%rbp)         # D
    movsd   %xmm0, -80(%rbp)        # alpha
    movsd   %xmm1, -88(%rbp)        # beta

    # ---------------- Phase 1: tmp = alpha * A * B ----------------
    mov     -8(%rbp), %r15          # i counter = ni
    test    %r15, %r15
    jle     .Lphase2

    mov     -40(%rbp), %r12         # tmp row ptr
    mov     -48(%rbp), %r13         # A row ptr

.Lp1_i:
    # ---- zero tmp row (nj doubles) ----
    mov     -16(%rbp), %rcx         # nj
    mov     %r12, %rdi
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %ymm3, %ymm3, %ymm3
    mov     %rcx, %rax
    and     $-4, %rax               # vector count
    je      .Lp1_zero_tail_init
    lea     (%rdi,%rax,8), %rdx     # end of vector part
.Lp1_zero_v:
    vmovupd %ymm3, (%rdi)
    add     $32, %rdi
    cmp     %rdx, %rdi
    jb      .Lp1_zero_v
.Lp1_zero_tail_init:
    sub     %rax, %rcx              # remaining
    je      .Lp1_zero_done
.Lp1_zero_s:
    vmovsd  %xmm2, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jne     .Lp1_zero_s
.Lp1_zero_done:

    # ---- accumulate over k ----
    mov     -24(%rbp), %r14         # k counter = nk
    test    %r14, %r14
    jle     .Lp1_next_i
    mov     -56(%rbp), %rbx         # B row ptr = B
    mov     %r13, %r11              # A element ptr for this row

.Lp1_k:
    vmovsd  (%r11), %xmm0           # A[i][k]
    vmulsd  -80(%rbp), %xmm0, %xmm0 # s = alpha * A[i][k]
    vbroadcastsd %xmm0, %ymm1       # ymm1 = s (4x)

    mov     -16(%rbp), %rcx         # nj
    mov     %r12, %rdi              # tmp row
    mov     %rbx, %rsi              # B row
    mov     %rcx, %rax
    and     $-4, %rax
    je      .Lp1_k_tail_init
    xor     %rdx, %rdx
.Lp1_k_v:
    vmovupd (%rsi,%rdx,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  (%rdi,%rdx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rdx,8)
    add     $4, %rdx
    cmp     %rax, %rdx
    jb      .Lp1_k_v
    lea     (%rdi,%rax,8), %rdi
    lea     (%rsi,%rax,8), %rsi
.Lp1_k_tail_init:
    sub     %rax, %rcx
    je      .Lp1_k_done
.Lp1_k_s:
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  (%rdi), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jne     .Lp1_k_s
.Lp1_k_done:

    add     $8, %r11                # next A element
    mov     -16(%rbp), %rax
    lea     (%rbx,%rax,8), %rbx     # next B row
    dec     %r14
    jne     .Lp1_k

.Lp1_next_i:
    mov     -16(%rbp), %rax
    lea     (%r12,%rax,8), %r12     # tmp += nj
    mov     -24(%rbp), %rax
    lea     (%r13,%rax,8), %r13     # A += nk
    dec     %r15
    jne     .Lp1_i

    # ---------------- Phase 2: D = beta*D + tmp * C ----------------
.Lphase2:
    mov     -8(%rbp), %r15          # i counter = ni
    test    %r15, %r15
    jle     .Ldone

    mov     -40(%rbp), %r12         # tmp row ptr
    mov     -72(%rbp), %r13         # D row ptr

.Lp2_i:
    # ---- D row *= beta ----
    vmovsd  -88(%rbp), %xmm0
    vbroadcastsd %xmm0, %ymm1
    mov     -32(%rbp), %rcx         # nl
    mov     %r13, %rdi
    mov     %rcx, %rax
    and     $-4, %rax
    je      .Lp2_scale_tail_init
    xor     %rdx, %rdx
.Lp2_scale_v:
    vmovupd (%rdi,%rdx,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rdx,8)
    add     $4, %rdx
    cmp     %rax, %rdx
    jb      .Lp2_scale_v
    lea     (%rdi,%rax,8), %rdi
.Lp2_scale_tail_init:
    sub     %rax, %rcx
    je      .Lp2_scale_done
.Lp2_scale_s:
    vmovsd  (%rdi), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jne     .Lp2_scale_s
.Lp2_scale_done:

    # ---- accumulate over k (0..nj) : D_row += tmp[i][k] * C[k][:] ----
    mov     -16(%rbp), %r14         # k counter = nj
    test    %r14, %r14
    jle     .Lp2_next_i
    mov     -64(%rbp), %rbx         # C row ptr
    mov     %r12, %r11              # tmp element ptr

.Lp2_k:
    vmovsd  (%r11), %xmm0           # tmp[i][k]
    vbroadcastsd %xmm0, %ymm1

    mov     -32(%rbp), %rcx         # nl
    mov     %r13, %rdi              # D row
    mov     %rbx, %rsi              # C row
    mov     %rcx, %rax
    and     $-4, %rax
    je      .Lp2_k_tail_init
    xor     %rdx, %rdx
.Lp2_k_v:
    vmovupd (%rsi,%rdx,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  (%rdi,%rdx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rdx,8)
    add     $4, %rdx
    cmp     %rax, %rdx
    jb      .Lp2_k_v
    lea     (%rdi,%rax,8), %rdi
    lea     (%rsi,%rax,8), %rsi
.Lp2_k_tail_init:
    sub     %rax, %rcx
    je      .Lp2_k_done
.Lp2_k_s:
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  (%rdi), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jne     .Lp2_k_s
.Lp2_k_done:

    add     $8, %r11                # next tmp element
    mov     -32(%rbp), %rax
    lea     (%rbx,%rax,8), %rbx     # next C row
    dec     %r14
    jne     .Lp2_k

.Lp2_next_i:
    mov     -16(%rbp), %rax
    lea     (%r12,%rax,8), %r12     # tmp += nj
    mov     -32(%rbp), %rax
    lea     (%r13,%rax,8), %r13     # D += nl
    dec     %r15
    jne     .Lp2_i

.Ldone:
    vzeroupper
    mov     -104(%rbp), %rbx
    mov     -112(%rbp), %r12
    mov     -120(%rbp), %r13
    mov     -128(%rbp), %r14
    mov     -136(%rbp), %r15
    mov     %rbp, %rsp
    pop     %rbp
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
