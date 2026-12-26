# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:
#   s[j] = 0 for all j < m
#   for i in 0..n-1:
#       q[i] = 0
#       for j in 0..m-1:
#           s[j] += r[i] * A[i*m + j]
#           q[i] += A[i*m + j] * p[j]
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX (256-bit) plus AVX2 broadcast.

    .text
    .globl  bicg
    .type   bicg, @function
    .p2align 4
bicg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              # r12 = m
    mov     %rsi, %r13              # r13 = n
    mov     %rcx, %rbp              # rbp = s
    mov     %r9,  %rbx              # rbx = p
    mov     %rdx, %r15              # r15 = A (current row pointer)
    mov     56(%rsp), %r14          # r14 = r (7th argument)

    # r11 = m & ~3   (number of elements processed vectorized)
    mov     %r12, %r11
    and     $-4, %r11
    # r9 = m & 3     (scalar tail length)
    mov     %r12, %r9
    and     $3,  %r9

    # ---------------- zero s[0..m-1] ----------------
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %rbp, %r10
    mov     %r12, %rcx
    shr     $2, %rcx
.Lzero_vec:
    test    %rcx, %rcx
    jz      .Lzero_mid
    vmovupd %ymm0, (%r10)
    add     $32, %r10
    dec     %rcx
    jnz     .Lzero_vec
.Lzero_mid:
    mov     %r12, %rcx
    and     $3, %rcx
    mov     %r12, %rax
    and     $-4, %rax
    lea     (%rbp,%rax,8), %r10
.Lzero_tail:
    test    %rcx, %rcx
    jz      .Lzero_done
    vmovsd  %xmm0, (%r10)
    add     $8, %r10
    dec     %rcx
    jnz     .Lzero_tail
.Lzero_done:

    # ---------------- main loops ----------------
    xor     %edi, %edi              # i = 0
.Lrow_loop:
    vxorpd  %ymm3, %ymm3, %ymm3     # ymm3: q accumulator (4 lanes)
    vmovsd  (%r14,%rdi,8), %xmm6    # xmm6 = r[i]
    vbroadcastsd %xmm6, %ymm5       # ymm5 = r[i] broadcast

    xor     %ecx, %ecx              # j = 0
.Lvec_loop:
    vmovupd (%r15,%rcx,8), %ymm1    # ymm1 = A[i*m + j .. j+3]
    vmovupd (%rbx,%rcx,8), %ymm2    # ymm2 = p[j .. j+3]
    vmulpd  %ymm2, %ymm1, %ymm0     # A * p
    vaddpd  %ymm0, %ymm3, %ymm3     # qacc += A*p
    vmovupd (%rbp,%rcx,8), %ymm2    # ymm2 = s[j .. j+3]
    vmulpd  %ymm1, %ymm5, %ymm0     # r[i] * A
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp,%rcx,8)    # s[j .. j+3] += r[i]*A
    add     $4, %rcx
    cmp     %r11, %rcx
    jb      .Lvec_loop

    # horizontal sum of ymm3 -> xmm0 (low 64 bits)
    vextractf128 $1, %ymm3, %xmm1
    vaddpd  %xmm3, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # scalar tail: j = jm4 .. m-1
    vxorpd  %xmm2, %xmm2, %xmm2     # tail q accumulation
    mov     %r9, %rax
    test    %rax, %rax
    jz      .Lno_tail
.Ltail_loop:
    vmovsd  (%r15,%rcx,8), %xmm7    # A[i*m + j]
    vmovsd  (%rbx,%rcx,8), %xmm3    # p[j]
    vmulsd  %xmm7, %xmm3, %xmm3     # A * p
    vaddsd  %xmm3, %xmm2, %xmm2     # qtail += A*p
    vmovsd  (%rbp,%rcx,8), %xmm3    # s[j]
    vmulsd  %xmm6, %xmm7, %xmm7     # r[i] * A
    vaddsd  %xmm7, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbp,%rcx,8)    # s[j] += r[i]*A
    inc     %rcx
    dec     %rax
    jnz     .Ltail_loop
.Lno_tail:
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rdi,8)     # q[i] = total sum

    # advance to next row
    lea     (%r15,%r12,8), %r15     # A row pointer += m
    inc     %rdi
    cmp     %r13, %rdi
    jb      .Lrow_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   bicg, .-bicg
