# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes, for 0 <= j <= i < n:
#     C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]
# (alpha * A * A^T added to beta * C, lower triangle incl. diagonal only).
# Entries above the diagonal are left untouched.
#
# GNU assembler, AT&T syntax, x86-64 System V. Uses AVX (128/256-bit), no FMA,
# no AVX-512, no external calls. Sizes are runtime arguments.

    .text
    .globl  syrk
    .type   syrk, @function
    .p2align 4
syrk:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # keep alpha / beta in scratch scalar registers
    movsd   %xmm0, %xmm15           # xmm15 = alpha
    movsd   %xmm1, %xmm14           # xmm14 = beta

    # register map:
    #   %rdi = n   %rsi = m   %rdx = C   %rcx = A
    #   %r8  = i   %r9  = row i of A      %r10 = row i of C
    #   %r11 = j   %r12..%r15 = rows j..j+3 of A
    #   %rbx = k   %rax = limits / scratch
    xor     %r8d, %r8d              # i = 0
.Liloop:
    cmp     %rdi, %r8
    jae     .Ldone

    # r9 = A + i*m (row i of A), r10 = C + i*n (row i of C)
    mov     %r8, %r9
    imul    %rsi, %r9
    mov     %r8, %r10
    imul    %rdi, %r10
    add     %rcx, %r9
    lea     (%rdx,%r10,8), %r10

    xor     %r11d, %r11d            # j = 0

    # ---- process C row i in blocks of 4 columns j..j+3 (while j+3 <= i) ----
.Ljblock:
    mov     %r8, %rax
    sub     %r11, %rax
    cmp     $3, %rax
    jl      .Ljtail                 # fewer than 4 columns left (j..i)

    # r12..r15 = A + (j+t)*m for t = 0..3
    mov     %r11, %r12
    imul    %rsi, %r12
    add     %rcx, %r12
    lea     (%r12,%rsi,8), %r13
    lea     (%r13,%rsi,8), %r14
    lea     (%r14,%rsi,8), %r15

    # four ymm dot-product accumulators over k, 4 doubles at a time
    mov     %rsi, %rax
    and     $-4, %rax               # klim = m & ~3
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xor     %ebx, %ebx
.Lkvec:
    cmp     %rax, %rbx
    jae     .Lkhsum
    vmovupd (%r9,%rbx,8), %ymm4     # A[i][k..k+3]
    vmovupd (%r12,%rbx,8), %ymm5    # A[j][k..k+3]
    vmovupd (%r13,%rbx,8), %ymm6    # A[j+1][k..k+3]
    vmovupd (%r14,%rbx,8), %ymm7    # A[j+2][k..k+3]
    vmovupd (%r15,%rbx,8), %ymm8    # A[j+3][k..k+3]
    vmulpd  %ymm5, %ymm4, %ymm9
    vaddpd  %ymm9, %ymm0, %ymm0
    vmulpd  %ymm6, %ymm4, %ymm9
    vaddpd  %ymm9, %ymm1, %ymm1
    vmulpd  %ymm7, %ymm4, %ymm9
    vaddpd  %ymm9, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm4, %ymm9
    vaddpd  %ymm9, %ymm3, %ymm3
    add     $4, %rbx
    jmp     .Lkvec

.Lkhsum:
    # horizontal sums of the four accumulators -> xmm0..xmm3
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm0, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm0
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm1, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm1
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm2, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm2
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm3, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm3

    # scalar k-tail (m mod 4 elements) added to each of the four dots
    mov     %rax, %rbx              # k = klim
.Lkt0:
    cmp     %rsi, %rbx
    jae     .Lkt0e
    vmovsd  (%r9,%rbx,8), %xmm4
    vmovsd  (%r12,%rbx,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    inc     %rbx
    jmp     .Lkt0
.Lkt0e:
    mov     %rax, %rbx
.Lkt1:
    cmp     %rsi, %rbx
    jae     .Lkt1e
    vmovsd  (%r9,%rbx,8), %xmm4
    vmovsd  (%r13,%rbx,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    inc     %rbx
    jmp     .Lkt1
.Lkt1e:
    mov     %rax, %rbx
.Lkt2:
    cmp     %rsi, %rbx
    jae     .Lkt2e
    vmovsd  (%r9,%rbx,8), %xmm4
    vmovsd  (%r14,%rbx,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    inc     %rbx
    jmp     .Lkt2
.Lkt2e:
    mov     %rax, %rbx
.Lkt3:
    cmp     %rsi, %rbx
    jae     .Lkt3e
    vmovsd  (%r9,%rbx,8), %xmm4
    vmovsd  (%r15,%rbx,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    inc     %rbx
    jmp     .Lkt3
.Lkt3e:

    # C[i][j+t] = beta*C[i][j+t] + alpha*dot_t   (t = 0..3)
    lea     (%r10,%r11,8), %rax
    vmovsd  (%rax), %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm0, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax)
    vmovsd  8(%rax), %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, 8(%rax)
    vmovsd  16(%rax), %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, 16(%rax)
    vmovsd  24(%rax), %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, 24(%rax)

    add     $4, %r11
    jmp     .Ljblock

    # ---- remaining 1..3 columns of row i, one column at a time ----
.Ljtail:
    cmp     %r8, %r11
    ja      .Lnexti                 # j > i -> row done
    mov     %r11, %r12
    imul    %rsi, %r12
    add     %rcx, %r12              # Aj = A + j*m

    # 2-wide xmm dot product over k
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %ebx, %ebx
    mov     %rsi, %rax
    and     $-2, %rax
.Ljt2:
    cmp     %rax, %rbx
    jae     .Ljt2e
    vmovupd (%r9,%rbx,8), %xmm1
    vmovupd (%r12,%rbx,8), %xmm2
    vmulpd  %xmm2, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    add     $2, %rbx
    jmp     .Ljt2
.Ljt2e:
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    # scalar tail if m is odd
    cmp     %rsi, %rbx
    jae     .Lkodde
    vmovsd  (%r9,%rbx,8), %xmm1
    vmovsd  (%r12,%rbx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Lkodde:
    # C[i][j] = beta*C[i][j] + alpha*dot
    lea     (%r10,%r11,8), %rax
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    inc     %r11
    jmp     .Ljtail

.Lnexti:
    inc     %r8
    jmp     .Liloop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   syrk, .-syrk
