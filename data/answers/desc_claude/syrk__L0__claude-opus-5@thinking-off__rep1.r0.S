    .text
    .globl syrk
    .type   syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Loop structure mirrors the reference exactly:
#   for i: for j<=i: C[i*n+j] *= beta
#          for k: for j<=i: C[i*n+j] += (alpha*A[i*m+k]) * A[j*m+k]
# The innermost j loop is vectorized 4-wide; each C element receives the
# same sequence of multiply/add operations as the scalar reference.

syrk:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm14           # alpha broadcast
    vbroadcastsd %xmm1, %ymm15           # beta  broadcast
    vmovapd %xmm0, %xmm12                # alpha scalar
    vmovapd %xmm1, %xmm13                # beta  scalar

    lea     0(,%rsi,8), %r11             # strideA = m*8 bytes
    mov     %rcx, %r9                    # A base
    mov     %rdx, %rbx                   # &C[i*n], i = 0
    mov     %rcx, %r12                   # &A[i*m], i = 0
    xor     %r10, %r10                   # i = 0

.Lrow_loop:
    lea     1(%r10), %r13                # len = i+1 (count of j values)

    # ---------- C[i*n + j] *= beta, j = 0 .. i ----------
    mov     %r13, %rax
    xor     %rcx, %rcx                   # j = 0
    mov     %rax, %rdx
    and     $-4, %rdx
    je      .Lscale_tail
.Lscale_vec:
    vmovupd (%rbx,%rcx,8), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rcx,8)
    add     $4, %rcx
    cmp     %rdx, %rcx
    jb      .Lscale_vec
.Lscale_tail:
    cmp     %rax, %rcx
    jae     .Lscale_done
.Lscale_s:
    vmovsd  (%rbx,%rcx,8), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rcx,8)
    add     $1, %rcx
    cmp     %rax, %rcx
    jb      .Lscale_s
.Lscale_done:

    # ---------- k loop ----------
    xor     %r14, %r14                   # k = 0
    mov     %r12, %r15                   # &A[i*m + k]

.Lk_loop:
    vmovsd  (%r15), %xmm0                # A[i*m+k]
    vmulsd  %xmm12, %xmm0, %xmm1         # t = alpha * A[i*m+k]  (scalar)
    vbroadcastsd %xmm1, %ymm2            # t broadcast

    lea     (%r9,%r14,8), %rcx           # pA = &A[0*m + k]
    mov     %rbx, %rdx                   # pC = &C[i*n + 0]
    mov     %r13, %rax                   # remaining j count

    cmp     $4, %rax
    jb      .Lj_tail

.Lj_vec:
    # gather A[(j+0..j+3)*m + k], stride = r11 bytes
    vmovsd  (%rcx), %xmm3
    vmovhpd (%rcx,%r11), %xmm3, %xmm3
    lea     (%rcx,%r11,2), %r8
    vmovsd  (%r8), %xmm4
    vmovhpd (%r8,%r11), %xmm4, %xmm4
    vinsertf128 $1, %xmm4, %ymm3, %ymm3

    vmovupd (%rdx), %ymm5
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx)

    add     $32, %rdx
    lea     (%rcx,%r11,4), %rcx
    sub     $4, %rax
    cmp     $4, %rax
    jae     .Lj_vec

.Lj_tail:
    test    %rax, %rax
    je      .Lj_done
.Lj_scalar:
    vmovsd  (%rcx), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%rdx), %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx)
    add     $8, %rdx
    add     %r11, %rcx
    sub     $1, %rax
    jne     .Lj_scalar
.Lj_done:

    add     $1, %r14
    add     $8, %r15
    cmp     %rsi, %r14
    jb      .Lk_loop

    # ---------- next row ----------
    add     $1, %r10
    lea     (%rbx,%rdi,8), %rbx          # &C[(i+1)*n]
    add     %r11, %r12                   # &A[(i+1)*m]
    cmp     %rdi, %r10
    jb      .Lrow_loop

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
