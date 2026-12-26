    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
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

    # broadcast alpha into ymm15
    vbroadcastsd %xmm0, %ymm15

    mov     %rsi, %r12          # r12 = n
    lea     0(,%rsi,8), %r13    # r13 = n*8 = row stride of B in bytes
    mov     %rdi, %r14          # r14 = m
    lea     0(,%rdi,8), %r15    # r15 = m*8 = row stride of A in bytes

    xor     %r8, %r8            # r8 = i
    mov     %rcx, %r9           # r9 = &B[i][0]

.Lrow_loop:
    # ---- inner: for k = i+1 .. m-1 : Brow_i += A[k][i] * B[k][:] ----
    lea     1(%r8), %r10        # r10 = k
    mov     %r9, %r11
    add     %r13, %r11          # r11 = &B[k][0]  (k = i+1)

    # &A[k][i] for k=i+1 : A + (i+1)*m*8 + i*8
    mov     %r10, %rax
    imul    %r15, %rax          # (i+1)*m*8
    lea     (%rdx,%rax), %rbx
    lea     (%rbx,%r8,8), %rbx  # rbx = &A[i+1][i]

    cmp     %r14, %r10
    jge     .Lscale

.Lk_loop:
    vbroadcastsd (%rbx), %ymm14     # a = A[k][i]

    xor     %rax, %rax              # j = 0
    mov     %r12, %rcx
    and     $-16, %rcx              # n16 = n & ~15
    jz      .Lk_tail8_chk

.Lk_v16:
    vmovupd (%r9,%rax,8), %ymm0
    vmovupd 32(%r9,%rax,8), %ymm1
    vmovupd 64(%r9,%rax,8), %ymm2
    vmovupd 96(%r9,%rax,8), %ymm3
    vmulpd  (%r11,%rax,8), %ymm14, %ymm4
    vmulpd  32(%r11,%rax,8), %ymm14, %ymm5
    vmulpd  64(%r11,%rax,8), %ymm14, %ymm6
    vmulpd  96(%r11,%rax,8), %ymm14, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vmovupd %ymm0, (%r9,%rax,8)
    vmovupd %ymm1, 32(%r9,%rax,8)
    vmovupd %ymm2, 64(%r9,%rax,8)
    vmovupd %ymm3, 96(%r9,%rax,8)
    add     $16, %rax
    cmp     %rcx, %rax
    jb      .Lk_v16

.Lk_tail8_chk:
    mov     %r12, %rcx
    sub     %rax, %rcx
    cmp     $8, %rcx
    jb      .Lk_tail4_chk
    vmovupd (%r9,%rax,8), %ymm0
    vmovupd 32(%r9,%rax,8), %ymm1
    vmulpd  (%r11,%rax,8), %ymm14, %ymm4
    vmulpd  32(%r11,%rax,8), %ymm14, %ymm5
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd %ymm0, (%r9,%rax,8)
    vmovupd %ymm1, 32(%r9,%rax,8)
    add     $8, %rax

.Lk_tail4_chk:
    mov     %r12, %rcx
    sub     %rax, %rcx
    cmp     $4, %rcx
    jb      .Lk_tail2_chk
    vmovupd (%r9,%rax,8), %ymm0
    vmulpd  (%r11,%rax,8), %ymm14, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)
    add     $4, %rax

.Lk_tail2_chk:
    mov     %r12, %rcx
    sub     %rax, %rcx
    cmp     $2, %rcx
    jb      .Lk_tail1_chk
    vmovupd (%r9,%rax,8), %xmm0
    vmulpd  (%r11,%rax,8), %xmm14, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vmovupd %xmm0, (%r9,%rax,8)
    add     $2, %rax

.Lk_tail1_chk:
    cmp     %r12, %rax
    jae     .Lk_next
    vmovsd  (%r9,%rax,8), %xmm0
    vmulsd  (%r11,%rax,8), %xmm14, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)

.Lk_next:
    add     %r13, %r11          # next B row
    add     %r15, %rbx          # next A row
    inc     %r10
    cmp     %r14, %r10
    jl      .Lk_loop

.Lscale:
    # ---- Brow_i *= alpha ----
    xor     %rax, %rax
    mov     %r12, %rcx
    and     $-16, %rcx
    jz      .Ls_tail8_chk

.Ls_v16:
    vmulpd  (%r9,%rax,8), %ymm15, %ymm0
    vmulpd  32(%r9,%rax,8), %ymm15, %ymm1
    vmulpd  64(%r9,%rax,8), %ymm15, %ymm2
    vmulpd  96(%r9,%rax,8), %ymm15, %ymm3
    vmovupd %ymm0, (%r9,%rax,8)
    vmovupd %ymm1, 32(%r9,%rax,8)
    vmovupd %ymm2, 64(%r9,%rax,8)
    vmovupd %ymm3, 96(%r9,%rax,8)
    add     $16, %rax
    cmp     %rcx, %rax
    jb      .Ls_v16

.Ls_tail8_chk:
    mov     %r12, %rcx
    sub     %rax, %rcx
    cmp     $8, %rcx
    jb      .Ls_tail4_chk
    vmulpd  (%r9,%rax,8), %ymm15, %ymm0
    vmulpd  32(%r9,%rax,8), %ymm15, %ymm1
    vmovupd %ymm0, (%r9,%rax,8)
    vmovupd %ymm1, 32(%r9,%rax,8)
    add     $8, %rax

.Ls_tail4_chk:
    mov     %r12, %rcx
    sub     %rax, %rcx
    cmp     $4, %rcx
    jb      .Ls_tail2_chk
    vmulpd  (%r9,%rax,8), %ymm15, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)
    add     $4, %rax

.Ls_tail2_chk:
    mov     %r12, %rcx
    sub     %rax, %rcx
    cmp     $2, %rcx
    jb      .Ls_tail1_chk
    vmulpd  (%r9,%rax,8), %xmm15, %xmm0
    vmovupd %xmm0, (%r9,%rax,8)
    add     $2, %rax

.Ls_tail1_chk:
    cmp     %r12, %rax
    jae     .Lrow_next
    vmulsd  (%r9,%rax,8), %xmm15, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)

.Lrow_next:
    add     %r13, %r9           # next B row
    inc     %r8
    cmp     %r14, %r8
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
