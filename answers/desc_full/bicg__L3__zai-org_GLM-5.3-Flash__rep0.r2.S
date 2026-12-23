# bicg: s = A^T * r,  q = A * p
# A is n x m row-major, s/p have m elements, q/r have n elements.
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# System V ABI: m=rdi, n=rsi, A=rdx, s=rcx, q=r8, p=r9, r=stack[16(%rbp)]

    .text
    .globl bicg
    .type  bicg, @function
bicg:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # %rbx = m, %rdi = n, %r10 = p, %r11 = r,
    # %r12 = i (row), %r13 = A (current row), %r14 = s, %r15 = q
    mov  %rdi, %rbx              # m
    mov  %rsi, %rdi              # n (keep in rdi)
    mov  %rdx, %r13              # A
    mov  %rcx, %r14              # s
    mov  %r8,  %r15              # q
    mov  %r9,  %r10              # p
    mov  16(%rbp), %r11          # r (7th argument: at rbp+16, since rbp+8 is the return address)

    # ---------------- first: zero s (its initial contents are undefined) ----------------
    vxorpd %ymm0, %ymm0, %ymm0
    xor  %eax, %eax              # j = 0
    mov  %rbx, %rcx              # count = m
.Lzero_loop:
    cmp  $4, %rcx
    jb   .Lzero_scalar
    vmovupd %ymm0, (%r14,%rax,8)
    add  $4, %rax
    sub  $4, %rcx
    jmp  .Lzero_loop
.Lzero_scalar:
    test %rcx, %rcx
    jz   .Lzero_done
.Lzero_scalar_loop:
    vmovsd %xmm0, (%r14,%rax,8)
    inc  %rax
    dec  %rcx
    jnz  .Lzero_scalar_loop
.Lzero_done:

    xor  %r12, %r12              # i = 0

.Lrow_loop:
    cmp  %r12, %rdi              # i vs n
    jle  .Ldone

    # ymm8 = broadcast(r[i])
    vmovsd (%r11,%r12,8), %xmm8
    vbroadcastsd %xmm8, %ymm8

    # ---------------- q[i] = dot(A_row_i, p) ----------------
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    xor  %eax, %eax              # j = 0 (element index)
    mov  %rbx, %rcx              # remaining count = m

.Ldot_loop:
    cmp  $16, %rcx
    jb   .Ldot_tail4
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
    jmp  .Ldot_loop

.Ldot_tail4:
    cmp  $4, %rcx
    jb   .Ldot_scalar
    vmovupd (%r13,%rax,8), %ymm4
    vmulpd (%r10,%rax,8), %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    add  $4, %rax
    sub  $4, %rcx
    jmp  .Ldot_tail4

.Ldot_scalar:
    test %rcx, %rcx
    jz   .Ldot_hadd
.Ldot_scalar_loop:
    vmovsd (%r13,%rax,8), %xmm4
    vmulsd (%r10,%rax,8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0
    inc  %rax
    dec  %rcx
    jnz  .Ldot_scalar_loop

.Ldot_hadd:
    # horizontal reduce ymm0..3 to scalar in xmm0 (both 64-bit lanes equal the total)
    vextractf128 $1, %ymm0, %xmm5
    vaddpd %xmm0, %xmm5, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm5
    vaddpd %xmm1, %xmm5, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vextractf128 $1, %ymm2, %xmm5
    vaddpd %xmm2, %xmm5, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm5
    vaddpd %xmm3, %xmm5, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%r12,8)  # q[i] = result

    # ---------------- s[0..m-1] += A_row_i * r[i] ----------------
    xor  %eax, %eax              # j = 0
    mov  %rbx, %rcx              # remaining count = m

.Lax_loop:
    cmp  $8, %rcx
    jb   .Lax_tail4
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd (%r13,%rax,8), %ymm8, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    vmovupd 32(%r14,%rax,8), %ymm4
    vmulpd 32(%r13,%rax,8), %ymm8, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, 32(%r14,%rax,8)
    add  $8, %rax
    sub  $8, %rcx
    jmp  .Lax_loop

.Lax_tail4:
    cmp  $4, %rcx
    jb   .Lax_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd (%r13,%rax,8), %ymm8, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    add  $4, %rax
    sub  $4, %rcx
    jmp  .Lax_tail4

.Lax_scalar:
    test %rcx, %rcx
    jz   .Lnext_row
.Lax_scalar_loop:
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd (%r13,%rax,8), %xmm8, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    inc  %rax
    dec  %rcx
    jnz  .Lax_scalar_loop

.Lnext_row:
    lea  (%r13,%rbx,8), %r13     # advance A to next row (skip m doubles)
    inc  %r12
    jmp  .Lrow_loop

.Ldone:
    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size bicg, .-bicg
