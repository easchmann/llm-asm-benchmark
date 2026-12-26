    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 16(%rbp) = r

bicg:
    push    %rbp
    mov     %rsp, %rbp
    push    %r12
    push    %r15

    mov     16(%rbp), %r15          # r pointer

    # ---- zero s[0..m-1] ----
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %rdi, %r10
    and     $-4, %r10               # m rounded down to multiple of 4
    xor     %rax, %rax
.Lzero4:
    cmp     %r10, %rax
    jge     .Lzero1
    vmovupd %ymm0, (%rcx,%rax,8)
    add     $4, %rax
    jmp     .Lzero4
.Lzero1:
    cmp     %rdi, %rax
    jge     .Lzero_done
    vmovsd  %xmm0, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lzero1
.Lzero_done:

    xor     %r11, %r11              # i = 0
    mov     %rdx, %r12              # pointer to row i of A

.Lrow:
    cmp     %rsi, %r11
    jge     .Ldone

    vbroadcastsd (%r15,%r11,8), %ymm3   # r[i] in all lanes
    vxorpd  %ymm1, %ymm1, %ymm1        # vector accumulator for q[i]
    vxorpd  %xmm2, %xmm2, %xmm2        # scalar accumulator for q[i]

    xor     %rax, %rax              # j = 0

.Lcol4:
    cmp     %r10, %rax
    jge     .Lcol1
    vmovupd (%r12,%rax,8), %ymm4        # A[i][j..j+3]
    vmovupd (%r9,%rax,8), %ymm5         # p[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1         # q accumulator

    vmulpd  %ymm3, %ymm4, %ymm7         # r[i]*A[i][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm6        # s[j..j+3]
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%rax,8)

    add     $4, %rax
    jmp     .Lcol4

.Lcol1:
    cmp     %rdi, %rax
    jge     .Lcol_done
    vmovsd  (%r12,%rax,8), %xmm4
    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmulsd  %xmm4, %xmm3, %xmm7
    vmovsd  (%rcx,%rax,8), %xmm6
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%rcx,%rax,8)

    inc     %rax
    jmp     .Lcol1

.Lcol_done:
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r11,8)

    lea     (%r12,%rdi,8), %r12     # next row
    inc     %r11
    jmp     .Lrow

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r12
    pop     %rbp
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
