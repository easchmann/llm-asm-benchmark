    .text
    .globl cholesky
    .type cholesky, @function

// long cholesky(long n, double *A)
//   rdi = n, rsi = A
// Cholesky-Banachiewicz (row by row), reads only the lower triangle.
cholesky:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Lok                    # n <= 0: nothing to do

    mov     %rdi, %r12              # r12 = n
    mov     %rsi, %r13              # r13 = A
    lea     0(,%r12,8), %r14        # r14 = row stride in bytes

    xor     %r8, %r8                # i = 0
    mov     %r13, %r9               # r9 = &A[i*n]

.Lrow_loop:
    # ---------- j = 0 .. i-1 ----------
    xor     %r10, %r10              # j = 0
    mov     %r13, %r11              # r11 = &A[j*n]
    test    %r8, %r8
    je      .Ldiag

.Lcol_loop:
    # dot = sum_{p<j} rowi[p]*rowj[p]
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    xor     %rcx, %rcx              # p = 0
    mov     %r10, %rbx              # remaining = j

    sub     $8, %rbx
    js      .Lk_tail4
.Lk_loop8:
    vmovupd 0(%r9,%rcx,8), %ymm1
    vmovupd 0(%r11,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    vmovupd 32(%r9,%rcx,8), %ymm1
    vmovupd 32(%r11,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm5
    add     $8, %rcx
    sub     $8, %rbx
    jns     .Lk_loop8
.Lk_tail4:
    add     $8, %rbx
    cmp     $4, %rbx
    jl      .Lk_tail1
    vmovupd 0(%r9,%rcx,8), %ymm1
    vmovupd 0(%r11,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    add     $4, %rcx
    sub     $4, %rbx
.Lk_tail1:
    test    %rbx, %rbx
    jle     .Lk_reduce
.Lk_loop1:
    vmovsd  0(%r9,%rcx,8), %xmm1
    vmulsd  0(%r11,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $1, %rcx
    sub     $1, %rbx
    jnz     .Lk_loop1

.Lk_reduce:
    vaddpd  %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm1, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0     # xmm0 = dot

    vmovsd  0(%r9,%r10,8), %xmm1    # A[i*n+j]
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  0(%r11,%r10,8), %xmm2   # L[j][j]
    vdivsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, 0(%r9,%r10,8)

    add     $1, %r10
    add     %r14, %r11
    cmp     %r8, %r10
    jl      .Lcol_loop

.Ldiag:
    # dot = sum_{p<i} rowi[p]^2
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    xor     %rcx, %rcx
    mov     %r8, %rbx               # remaining = i

    sub     $8, %rbx
    js      .Ld_tail4
.Ld_loop8:
    vmovupd 0(%r9,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    vmovupd 32(%r9,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5
    add     $8, %rcx
    sub     $8, %rbx
    jns     .Ld_loop8
.Ld_tail4:
    add     $8, %rbx
    cmp     $4, %rbx
    jl      .Ld_tail1
    vmovupd 0(%r9,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    add     $4, %rcx
    sub     $4, %rbx
.Ld_tail1:
    test    %rbx, %rbx
    jle     .Ld_reduce
.Ld_loop1:
    vmovsd  0(%r9,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $1, %rcx
    sub     $1, %rbx
    jnz     .Ld_loop1

.Ld_reduce:
    vaddpd  %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm1, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    vmovsd  0(%r9,%r8,8), %xmm1     # A[i*n+i]
    vsubsd  %xmm0, %xmm1, %xmm1     # s

    vxorpd  %xmm2, %xmm2, %xmm2
    vcomisd %xmm2, %xmm1            # s ? 0
    jbe     .Lfail                  # s <= 0, or unordered (NaN)

    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, 0(%r9,%r8,8)

    add     $1, %r8
    add     %r14, %r9
    cmp     %r12, %r8
    jl      .Lrow_loop

.Lok:
    xor     %eax, %eax
    jmp     .Ldone

.Lfail:
    lea     1(%r8), %rax            # k+1 with k = i

.Ldone:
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
