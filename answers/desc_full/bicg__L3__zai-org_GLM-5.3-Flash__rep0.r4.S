# bicg: s = A^T * r,  q = A * p
# A is n x m row-major (element (i,j) at A[i*m + j]).
# s, p: m elements; q, r: n elements.  s and q are outputs (initially undefined).
#
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# System V x86-64:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8 at entry] = r
#
# GNU assembler, AT&T syntax. Uses AVX (no AVX-512). No calls.

    .text
    .globl bicg
    .type  bicg, @function
    .p2align 4
bicg:
    mov  8(%rsp), %r11          # %r11 = r (7th arg: [rsp]=retaddr, [rsp+8]=first stack arg)
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbx             # %rbx = m
    mov  %rsi, %r12             # %r12 = n
    mov  %rdx, %r13             # %r13 = A (current row pointer)
    mov  %rcx, %r14             # %r14 = s
    mov  %r8,  %r15             # %r15 = q
    mov  %r9,  %r10             # %r10 = p

    # ---------------- zero s[0..m-1] ----------------
    vxorpd %xmm0, %xmm0, %xmm0
    xor  %eax, %eax             # element index
    mov  %rbx, %rcx             # remaining count
.Lzero4:
    cmp  $4, %rcx
    jb   .Lzero1
    vmovupd %ymm0, (%r14,%rax,8)
    add  $4, %rax
    sub  $4, %rcx
    jmp  .Lzero4
.Lzero1:
    test %rcx, %rcx
    jz   .Lzeroed
.Lzero1l:
    vmovsd %xmm0, (%r14,%rax,8)
    inc  %rax
    dec  %rcx
    jnz  .Lzero1l
.Lzeroed:

    xor  %esi, %esi             # i = 0 (row index)

.Lrow:
    cmp  %r12, %rsi             # i vs n
    jge  .Ldone                 # done when i >= n

    # ymm8 = broadcast(r[i])
    vmovsd (%r11,%rsi,8), %xmm8
    vbroadcastsd %xmm8, %ymm8

    # ---------------- q[i] = sum_j A[i*m+j] * p[j] ----------------
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    xor  %eax, %eax             # element index j
    mov  %rbx, %rcx             # remaining count = m

.Ldot16:
    cmp  $16, %rcx
    jb   .Ldot4
    vmovupd (%r13,%rax,8), %ymm4
    vmulpd (%r10,%rax,8), %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    vmovupd 32(%r13,%rax,8), %ymm5
    vmulpd 32(%r10,%rax,8), %ymm5, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1
    vmovupd 64(%r13,%rax,8), %ymm5
    vmulpd 64(%r10,%rax,8), %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2
    vmovupd 96(%r13,%rax,8), %ymm5
    vmulpd 96(%r10,%rax,8), %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3
    add  $16, %rax
    sub  $16, %rcx
    jmp  .Ldot16

.Ldot4:
    cmp  $4, %rcx
    jb   .Ldot1
    vmovupd (%r13,%rax,8), %ymm4
    vmulpd (%r10,%rax,8), %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    add  $4, %rax
    sub  $4, %rcx
    jmp  .Ldot4

.Ldot1:
    test %rcx, %rcx
    jz   .Ldotred
.Ldot1l:
    vmovsd (%r13,%rax,8), %xmm4
    vmulsd (%r10,%rax,8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0
    inc  %rax
    dec  %rcx
    jnz  .Ldot1l

.Ldotred:
    # horizontal reduce ymm0..ymm3 into scalars, then accumulate
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm0, %xmm4, %xmm4          # low128 + high128
    vhaddpd %xmm4, %xmm4, %xmm4         # xmm4 lane0 = full sum of ymm0
    vextractf128 $1, %ymm1, %xmm5
    vaddpd %xmm1, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5         # xmm5 lane0 = full sum of ymm1
    vextractf128 $1, %ymm2, %xmm6
    vaddpd %xmm2, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6         # xmm6 lane0 = full sum of ymm2
    vextractf128 $1, %ymm3, %xmm7
    vaddpd %xmm3, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7         # xmm7 lane0 = full sum of ymm3
    vaddsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm6, %xmm4, %xmm4
    vaddsd %xmm7, %xmm4, %xmm4
    vmovsd %xmm4, (%r15,%rsi,8)         # q[i] = result

    # ---------------- s[j] += A[i*m+j] * r[i] ----------------
    xor  %eax, %eax             # element index j
    mov  %rbx, %rcx             # remaining count = m

.Lax4:
    cmp  $4, %rcx
    jb   .Lax1
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd (%r13,%rax,8), %ymm8, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    add  $4, %rax
    sub  $4, %rcx
    jmp  .Lax4

.Lax1:
    test %rcx, %rcx
    jz   .Lnext
.Lax1l:
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd (%r13,%rax,8), %xmm8, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    inc  %rax
    dec  %rcx
    jnz  .Lax1l

.Lnext:
    lea  (%r13,%rbx,8), %r13    # advance A to next row (m doubles)
    inc  %rsi
    jmp  .Lrow

.Ldone:
    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size bicg, .-bicg
