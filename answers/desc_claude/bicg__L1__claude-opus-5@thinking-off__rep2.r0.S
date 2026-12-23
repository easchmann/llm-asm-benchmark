    .text
    .globl  bicg
    .type   bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r

bicg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     16(%rbp), %r15          # r15 = r  (return addr at 8, saved rbp at 0)

    # ---- s[0..m-1] = 0 ----
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rax, %rax
    mov     %rdi, %r10
    and     $-4, %r10               # r10 = m & ~3
    jmp     .Lzchk
.Lzloop:
    vmovupd %ymm0, (%rcx,%rax,8)
    add     $4, %rax
.Lzchk:
    cmp     %r10, %rax
    jl      .Lzloop
.Lztail:
    cmp     %rdi, %rax
    jge     .Lzdone
    vmovsd  %xmm0, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lztail
.Lzdone:

    # ---- main loop over rows ----
    xor     %r11, %r11              # r11 = i
    mov     %rdi, %r12
    shl     $3, %r12                # r12 = m*8 = row byte stride

.Lrow:
    cmp     %rsi, %r11
    jge     .Lend

    # broadcast r[i]
    vbroadcastsd (%r15,%r11,8), %ymm3        # ymm3 = r[i] x4

    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator for q[i]
    xor     %rax, %rax              # j = 0

    cmp     %r10, %rax
    jge     .Lcoltail

.Lcol4:
    vmovupd (%rdx,%rax,8), %ymm2            # A[i][j..j+3]
    vmulpd  (%r9,%rax,8), %ymm2, %ymm4      # * p[j..]
    vaddpd  %ymm4, %ymm1, %ymm1             # accumulate
    vmulpd  %ymm3, %ymm2, %ymm5             # r[i]*A[i][j..]
    vaddpd  (%rcx,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)
    add     $4, %rax
    cmp     %r10, %rax
    jl      .Lcol4

.Lcoltail:
    # horizontal sum of ymm1 into xmm1
    vextractf128 $1, %ymm1, %xmm6
    vaddpd  %xmm6, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm1

.Lcol1:
    cmp     %rdi, %rax
    jge     .Lcolend
    vmovsd  (%rdx,%rax,8), %xmm2
    vmovsd  (%r9,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    vmulsd  %xmm3, %xmm2, %xmm5
    vaddsd  (%rcx,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lcol1

.Lcolend:
    vmovsd  %xmm1, (%r8,%r11,8)             # q[i]
    add     %r12, %rdx                      # next row
    inc     %r11
    jmp     .Lrow

.Lend:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
