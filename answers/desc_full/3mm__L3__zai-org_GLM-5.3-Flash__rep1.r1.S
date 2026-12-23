# mm3.S
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes:  E = A*B   (ni x nk  *  nk x nj  ->  ni x nj)
#            F = C*D   (nj x nm  *  nm x nl  ->  nj x nl)
#            G = E*F   (ni x nj  *  nj x nl  ->  ni x nl)
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses only SSE2/AVX/AVX2 (no AVX-512, no FMA3).

    .text
    .globl  mm3
    .type   mm3, @function

# ---------------------------------------------------------------------------
# mm3
#
# Register args: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
# Stack args (at entry, after return address): 8(%rsp)=A 16=B 24=F 32=C
#                                               40=D 48=G
# After 6 pushes: A @ 56(%rsp)  B @ 64  F @ 72  C @ 80  D @ 88  G @ 96
# ---------------------------------------------------------------------------
mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # stash sizes and scratch pointers in callee-saved registers
    mov     %rdi, %rbx              # ni
    mov     %rsi, %rbp              # nj
    mov     %rcx, %r12              # nl
    mov     %r8,  %r13              # nm
    mov     %r9,  %r14              # E
    mov     72(%rsp), %r15          # F

    # ---- E = A * B :  matmul(ni, nj, nk, A, B, E) ----
    # rdi=ni, rsi=nj, rdx=nk, r9=E already in place
    mov     56(%rsp), %rcx          # A
    mov     64(%rsp), %r8           # B
    call    m3mul

    # ---- F = C * D :  matmul(nj, nl, nm, C, D, F) ----
    mov     %rbp, %rdi              # nr  = nj
    mov     %r12, %rsi              # nc  = nl
    mov     %r13, %rdx              # kk  = nm
    mov     80(%rsp), %rcx          # C
    mov     88(%rsp), %r8           # D
    mov     %r15, %r9               # F
    call    m3mul

    # ---- G = E * F :  matmul(ni, nl, nj, E, F, G) ----
    mov     %rbx, %rdi              # nr  = ni
    mov     %r12, %rsi              # nc  = nl
    mov     %rbp, %rdx              # kk  = nj
    mov     %r14, %rcx              # E
    mov     %r15, %r8               # F
    mov     96(%rsp), %r9           # G
    call    m3mul

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   mm3, .-mm3

# ---------------------------------------------------------------------------
# internal helper:  Z = X * Y
#
#   rdi = nr  (# rows of X, # rows of Z)
#   rsi = nc  (# cols of Y, # cols of Z)
#   rdx = kk  (inner dimension)
#   rcx = X   (nr x kk, row major)
#   r8  = Y   (kk x nc, row major)
#   r9  = Z   (nr x nc, row major, uninitialized)
#
# For each row i of X:  Z[i][j] = sum_k X[i][k] * Y[k][j]
#
# Vectorized over j: 4 x ymm (16 doubles) blocks, then ymm 4-wide blocks,
# then scalar leftovers.  All accesses are unaligned-safe.
# ---------------------------------------------------------------------------
m3mul:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r14              # row counter (nr)
    mov     %rcx, %r10              # r10 = current X row pointer
    mov     %r9,  %r11              # r11 = current Z row pointer
    mov     %rdx, %rbp
    shl     $3, %rbp                # rbp = X row increment (kk * 8)
    shl     $3, %rsi                # rsi = row stride of Y and Z (nc * 8)
    mov     %rsi, %r12
    and     $-128, %r12             # r12 = end of full 16-column blocks
    mov     %rsi, %r13
    and     $-32, %r13              # r13 = end of full 4-column blocks

    .p2align 4
.Lrow:
    xor     %ebx, %ebx              # rbx = column byte offset within row

    # ---------- full 16-column (4 x ymm) blocks ----------
.Lcol16:
    cmp     %r12, %rbx
    jae     .Ltail4
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xor     %eax, %eax              # k = 0
    mov     %rbx, %r15              # r15 = byte offset of Y[k][j]

.Lk16:
    vmovsd  (%r10,%rax,8), %xmm8    # alpha = X[i][k]
    vbroadcastsd %xmm8, %ymm8
    vmovupd (%r8,%r15), %ymm9
    vmulpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm0, %ymm0
    vmovupd 32(%r8,%r15), %ymm9
    vmulpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm1, %ymm1
    vmovupd 64(%r8,%r15), %ymm9
    vmulpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm2, %ymm2
    vmovupd 96(%r8,%r15), %ymm9
    vmulpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm3, %ymm3
    inc     %rax
    add     %rsi, %r15              # advance to next row of Y
    cmp     %rdx, %rax
    jb      .Lk16

    vmovupd %ymm0, (%r11,%rbx)
    vmovupd %ymm1, 32(%r11,%rbx)
    vmovupd %ymm2, 64(%r11,%rbx)
    vmovupd %ymm3, 96(%r11,%rbx)
    add     $128, %rbx
    jmp     .Lcol16

    # ---------- full 4-column (1 x ymm) blocks ----------
    .p2align 4
.Ltail4:
    cmp     %r13, %rbx
    jae     .Lscalar
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %eax, %eax
    mov     %rbx, %r15

.Lk4:
    vmovsd  (%r10,%rax,8), %xmm8
    vbroadcastsd %xmm8, %ymm8
    vmovupd (%r8,%r15), %ymm9
    vmulpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm0, %ymm0
    inc     %rax
    add     %rsi, %r15
    cmp     %rdx, %rax
    jb      .Lk4

    vmovupd %ymm0, (%r11,%rbx)
    add     $32, %rbx
    jmp     .Ltail4

    # ---------- leftover columns (scalar) ----------
    .p2align 4
.Lscalar:
    cmp     %rsi, %rbx
    jae     .Lnextrow
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %eax, %eax
    mov     %rbx, %r15

.Lk1:
    vmovsd  (%r10,%rax,8), %xmm1    # X[i][k]
    vmulsd  (%r8,%r15), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    add     %rsi, %r15
    cmp     %rdx, %rax
    jb      .Lk1

    vmovsd  %xmm0, (%r11,%rbx)
    add     $8, %rbx
    jmp     .Lscalar

.Lnextrow:
    vzeroupper
    add     %rbp, %r10              # next row of X
    add     %rsi, %r11              # next row of Z
    dec     %r14
    jnz     .Lrow

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   m3mul, .-m3mul
