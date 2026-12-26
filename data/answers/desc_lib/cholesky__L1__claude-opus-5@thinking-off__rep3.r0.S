    .text
    .globl cholesky
    .type cholesky, @function

# long cholesky(long n, double *A)
#   rdi = n, rsi = A
#
# Column-oriented Cholesky (lower triangular, in place).
# Returns 0 on success, or j+1 if the j-th pivot is not > 0.
cholesky:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8            # n
    mov     %rsi, %r9            # A base
    test    %r8, %r8
    jle     .Lok

    xor     %r10, %r10           # j = 0

.Ljloop:
    # r11 = &A[j][0] = A + j*n*8
    mov     %r10, %rax
    imul    %r8, %rax
    shl     $3, %rax
    lea     (%r9,%rax), %r11

    # ----------------------------------------------------------
    # d = A[j][j] - sum_{k<j} A[j][k]^2
    # ----------------------------------------------------------
    mov     %r10, %rcx           # count = j
    mov     %r11, %rsi           # ptr = &A[j][0]
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2

    mov     %rcx, %rax
    shr     $3, %rax             # number of 8-element blocks
    test    %rax, %rax
    je      .Ldiag_tail4
.Ldiag8:
    vmovupd (%rsi), %ymm3
    vmovupd 32(%rsi), %ymm4
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    add     $64, %rsi
    dec     %rax
    jne     .Ldiag8
.Ldiag_tail4:
    vaddpd  %ymm2, %ymm1, %ymm1
    and     $7, %rcx
    mov     %rcx, %rax
    shr     $2, %rax
    test    %rax, %rax
    je      .Ldiag_red
    vmovupd (%rsi), %ymm3
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $32, %rsi
.Ldiag_red:
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm0

    and     $3, %rcx
    je      .Ldiag_done
.Ldiag1:
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    add     $8, %rsi
    dec     %rcx
    jne     .Ldiag1
.Ldiag_done:
    vmovsd  (%r11,%r10,8), %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5     # d

    vxorpd  %xmm6, %xmm6, %xmm6
    vcomisd %xmm6, %xmm5            # compare d with 0
    jbe     .Lfail                  # not (d > 0)  (also catches NaN via CF/ZF)
    jp      .Lfail

    vsqrtsd %xmm5, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%r10,8)
    vmovapd %xmm5, %xmm15           # pivot

    # ----------------------------------------------------------
    # rows i = j+1 .. n-1
    # ----------------------------------------------------------
    lea     1(%r10), %r12           # i
    cmp     %r8, %r12
    jge     .Lnext_j

    mov     %r12, %rax
    imul    %r8, %rax
    shl     $3, %rax
    lea     (%r9,%rax), %r13        # &A[i][0]

    mov     %r8, %r14
    shl     $3, %r14                # row stride in bytes

.Liloop:
    mov     %r10, %rcx              # count = j
    mov     %r13, %rsi              # pi = &A[i][0]
    mov     %r11, %rdi              # pj = &A[j][0]
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2

    mov     %rcx, %rax
    shr     $3, %rax
    test    %rax, %rax
    je      .Ldot_tail4
.Ldot8:
    vmovupd (%rsi), %ymm3
    vmovupd 32(%rsi), %ymm4
    vmovupd (%rdi), %ymm5
    vmovupd 32(%rdi), %ymm6
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    add     $64, %rsi
    add     $64, %rdi
    dec     %rax
    jne     .Ldot8
.Ldot_tail4:
    vaddpd  %ymm2, %ymm1, %ymm1
    and     $7, %rcx
    mov     %rcx, %rax
    shr     $2, %rax
    test    %rax, %rax
    je      .Ldot_red
    vmovupd (%rsi), %ymm3
    vmovupd (%rdi), %ymm5
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $32, %rsi
    add     $32, %rdi
.Ldot_red:
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm0

    and     $3, %rcx
    je      .Ldot_done
.Ldot1:
    vmovsd  (%rsi), %xmm3
    vmovsd  (%rdi), %xmm5
    vmulsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jne     .Ldot1
.Ldot_done:
    vmovsd  (%r13,%r10,8), %xmm4
    vsubsd  %xmm0, %xmm4, %xmm4
    vdivsd  %xmm15, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%r10,8)

    add     %r14, %r13
    inc     %r12
    cmp     %r8, %r12
    jl      .Liloop

.Lnext_j:
    inc     %r10
    cmp     %r8, %r10
    jl      .Ljloop

.Lok:
    xor     %eax, %eax
    jmp     .Lret

.Lfail:
    lea     1(%r10), %rax

.Lret:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
