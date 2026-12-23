# mm3 — G = (A*B) * (C*D), using E and F as scratch for the two products.
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V: ni=rdi, nj=rsi, nk=rdx, nl=rcx, nm=r8, E=r9,
#           A=8(rsp), B=16(rsp), F=24(rsp), C=32(rsp), D=40(rsp), G=48(rsp) on entry.

    .text
    .globl  mm3
    .type   mm3, @function

# MM3MUL p, r, q, xstart, yaddr, zaddr
# Computes X = Y * Z with X p x q, Y p x r, Z r x q, all row-major doubles.
# p, r, q are bare register names (no leading %); they get %-prefixed in the body.
# xstart/yaddr/zaddr may be memory operands (stack slots) or plain registers.
# Register usage inside:
#   rbx  - row index i
#   r13  - pointer to row i of X (advances 8*q per row)
#   r14  - pointer to row i of Y (advances 8*r per row)
#   rbp  - inner index k (0 .. r-1)
#   r15  - pointer to current row k of Z (reset to Z each row, advances 8*q)
#   rax  - column index j; r10 - q & -4 (vector length)
#   ymm0 - broadcast of Y[i][k]; ymm1, ymm2 - temporaries
.macro MM3MUL p, r, q, xstart, yaddr, zaddr
    mov     %\q, %r10                   # r10 = q & -4
    and     $-4, %r10
    mov     \xstart, %r13               # r13 = X start
    mov     \yaddr, %r14                # r14 = Y start
    xor     %ebx, %ebx                  # i = 0
.L\@row:
    cmp     %\p, %rbx                   # i < p ?
    jae     .L\@rdone

    # ---- zero row i of X (contents undefined), vector part then scalar tail
    xor     %eax, %eax                  # j = 0        (FIX: was %r10, so the
    vpxor   %xmm1, %xmm1, %xmm1         #               vector part was skipped)
.L\@zv:
    cmp     %r10, %rax
    jae     .L\@zs
    vmovupd %ymm1, (%r13,%rax,8)
    add     $4, %rax
    jmp     .L\@zv
.L\@zs:
    cmp     %\q, %rax
    jae     .L\@zdone
    vmovsd  %xmm1, (%r13,%rax,8)
    inc     %rax
    jmp     .L\@zs
.L\@zdone:

    # ---- row i of X += Y[i][k] * Z[k][:] for k = 0 .. r-1
    mov     \zaddr, %r15                # r15 = Z start for this row
    xor     %ebp, %ebp                  # k = 0
.L\@k:
    cmp     %\r, %rbp
    jae     .L\@kdone
    vbroadcastsd (%r14,%rbp,8), %ymm0 # broadcast Y[i][k]
    xor     %eax, %eax                  # j = 0
.L\@jv:
    cmp     %r10, %rax                  # vector part: 4 columns at a time
    jae     .L\@js
    vmulpd  (%r15,%rax,8), %ymm0, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    add     $4, %rax
    jmp     .L\@jv
.L\@js:
    cmp     %\q, %rax                   # scalar tail
    jae     .L\@jdone
    vmovsd  (%r15,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    inc     %rax
    jmp     .L\@js
.L\@jdone:
    lea     (%r15,%\q,8), %r15          # next row of Z
    inc     %rbp
    jmp     .L\@k
.L\@kdone:
    lea     (%r13,%\q,8), %r13          # next row of X
    lea     (%r14,%\r,8), %r14          # next row of Y
    inc     %rbx
    jmp     .L\@row
.L\@rdone:
.endm

mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # After 6 pushes: return address at 48(%rsp), so stack args are
    # A=56(%rsp), B=64(%rsp), F=72(%rsp), C=80(%rsp), D=88(%rsp), G=96(%rsp).

    # a) E = A * B : p=ni, r=nk, q=nj, X=E (r9), Y=A, Z=B
    MM3MUL  rdi, rdx, rsi, %r9, 56(%rsp), 64(%rsp)

    # b) F = C * D : p=nj, r=nm, q=nl, X=F, Y=C, Z=D
    MM3MUL  rsi, r8, rcx, 72(%rsp), 80(%rsp), 88(%rsp)

    # c) G = E * F : p=ni, r=nj, q=nl, X=G, Y=E (pointer already in r9), Z=F
    MM3MUL  rdi, rsi, rcx, 96(%rsp), %r9, 72(%rsp)

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   mm3, . - mm3
