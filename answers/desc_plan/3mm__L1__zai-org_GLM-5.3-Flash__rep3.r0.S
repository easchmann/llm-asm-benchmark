# mm3.S — GNU assembler, AT&T syntax, x86-64 System V
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Phase 1: E (ni x nj)  = A (ni x nk) * B (nk x nj)
# Phase 2: F (nj x nl)  = C (nj x nm) * D (nm x nl)
# Phase 3: G (ni x nl)  = E (ni x nj) * F (nj x nl)
#
# One internal kernel .Lmul(r, c1, c2, M1, M2, out) is called three times.
# Kernel formulation: for each output row i and each block of output columns,
# accumulate in ymm lanes while looping over k, broadcasting M1[i][k] and
# FMA-free multiply-adding (vmulpd + vaddpd, pure AVX1) with row k of M2.
# Columns are covered in three layers: 16-wide blocks, 4-wide blocks, scalar tail.

    .text
    .globl mm3
    .type mm3, @function

mm3:
    push %rbp
    mov  %rsp, %rbp
    sub  $48, %rsp                 # rsp is 16-aligned here (entry rsp%16=8, push rbp ->0, sub 48 ->0)

    # Local frame (kernel clobbers all caller-saved regs, so spill these):
    #  (%rsp)=ni  8(%rsp)=nj  16(%rsp)=nk  24(%rsp)=nl  32(%rsp)=nm  40(%rsp)=E
    # Stack args stay where the caller left them:
    #  16(%rbp)=A  24(%rbp)=B  32(%rbp)=F  40(%rbp)=C  48(%rbp)=D  56(%rbp)=G
    mov  %rdi, (%rsp)              # ni
    mov  %rsi, 8(%rsp)             # nj
    mov  %rdx, 16(%rsp)            # nk
    mov  %rcx, 24(%rsp)            # nl
    mov  %r8,  32(%rsp)            # nm
    mov  %r9,  40(%rsp)            # E

    # ---------------- Phase 1: E = A * B  (r=ni, c1=nk, c2=nj) ----------------
    mov  %rdx, %rax                # rax = nk
    mov  %rsi, %rdx                # rdx = nj        (c2)
    mov  %rax, %rsi                # rsi = nk        (c1)
    mov  (%rsp),   %rdi            # rdi = ni        (r)
    mov  40(%rsp), %r9             # r9  = E         (out)
    mov  16(%rbp), %rcx            # rcx = A         (M1)
    mov  24(%rbp), %r8             # r8  = B         (M2)
    call .Lmul

    # ---------------- Phase 2: F = C * D  (r=nj, c1=nm, c2=nl) ----------------
    mov  8(%rsp),  %rdi            # rdi = nj        (r)
    mov  32(%rsp), %rsi            # rsi = nm        (c1)
    mov  24(%rsp), %rdx            # rdx = nl        (c2)
    mov  40(%rbp), %rcx            # rcx = C         (M1)
    mov  48(%rbp), %r8             # r8  = D         (M2)
    mov  32(%rbp), %r9             # r9  = F         (out)
    call .Lmul

    # ---------------- Phase 3: G = E * F  (r=ni, c1=nj, c2=nl) ----------------
    mov  (%rsp),   %rdi            # rdi = ni        (r)
    mov  8(%rsp),  %rsi            # rsi = nj        (c1)
    mov  24(%rsp), %rdx            # rdx = nl        (c2)
    mov  40(%rsp), %rcx            # rcx = E         (M1)
    mov  32(%rbp), %r8             # r8  = F         (M2)
    mov  56(%rbp), %r9             # r9  = G         (out)
    call .Lmul

    vzeroupper
    leave
    ret
    .size mm3, .-mm3

# ---------------------------------------------------------------------------
# .Lmul — internal kernel (leaf): out(r x c2) = M1(r x c1) * M2(c1 x c2)
#
# Entry:  rdi = r    (rows of M1 / output; row countdown)
#         rsi = c1   (contraction dimension)
#         rdx = c2   (columns of M2 / output)
#         rcx = M1 pointer (walks row by row)
#         r8  = M2 pointer (base, fixed)
#         r9  = output pointer (walks row by row)
#
# Clobbers: rax, rdi, rsi, rdx, rcx, r8, r9, r10, r11, ymm0-ymm7.
# Preserves: rbx, r12, r13, r14 (saved/restored here), rbp, rsp.
# ---------------------------------------------------------------------------
.Lmul:
    push %rbx
    push %r12
    push %r13
    push %r14

    # Strides (all 64-bit):
    mov  %rdx, %r12
    shl  $3,   %r12                # r12 = 8*c2  : M2 row stride and output row stride (bytes)
    mov  %rsi, %r13
    shl  $3,   %r13                # r13 = 8*c1  : M1 row stride (bytes)
    mov  %rdx, %r14
    and  $-16, %r14
    shl  $3,   %r14                # r14 = (c2 & ~15)*8 : byte end of 16-wide part
    mov  %rdx, %rbx
    and  $-4,  %rbx
    shl  $3,   %rbx                # rbx = (c2 & ~3)*8  : byte end of 4-wide part

.Lrow:                             # ---- one output row i ----
    xor  %r10, %r10                # r10 = byte offset of current output column group

    # ---- Level A: 16-wide blocks (4 x 4-double sub-blocks), while r10 < r14 ----
.La:
    cmp  %r14, %r10
    jae  .Ladone
    vxorps %ymm0, %ymm0, %ymm0
    vxorps %ymm1, %ymm1, %ymm1
    vxorps %ymm2, %ymm2, %ymm2
    vxorps %ymm3, %ymm3, %ymm3
    mov  %r8,  %rax                # rax -> row 0 of M2
    xor  %r11, %r11                # k = 0
.Lak:
    cmp  %rsi, %r11
    jae  .Lakdone
    vbroadcastsd (%rcx,%r11,8), %ymm4      # ymm4 = M1[i][k] in all 4 lanes
    vmovupd (%rax,%r10), %ymm5             # M2[k][j .. j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd 32(%rax,%r10), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmovupd 64(%rax,%r10), %ymm7
    vmulpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmovupd 96(%rax,%r10), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    add  %r12, %rax                # next row of M2
    inc  %r11                      # k++
    jmp  .Lak
.Lakdone:
    vmovupd %ymm0,  (%r9,%r10)
    vmovupd %ymm1, 32(%r9,%r10)
    vmovupd %ymm2, 64(%r9,%r10)
    vmovupd %ymm3, 96(%r9,%r10)
    add  $128, %r10
    jmp  .La
.Ladone:

    # ---- Level B: 4-wide blocks, while r10 < rbx (at most 3 blocks) ----
.Lb:
    cmp  %rbx, %r10
    jae  .Lbdone
    vxorps %ymm0, %ymm0, %ymm0
    mov  %r8,  %rax
    xor  %r11, %r11
.Lbk:
    cmp  %rsi, %r11
    jae  .Lbkdone
    vbroadcastsd (%rcx,%r11,8), %ymm4
    vmovupd (%rax,%r10), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    add  %r12, %rax
    inc  %r11
    jmp  .Lbk
.Lbkdone:
    vmovupd %ymm0, (%r9,%r10)
    add  $32, %r10
    jmp  .Lb
.Lbdone:

    # ---- Level C: scalar tail, while r10 < 8*c2 (at most 3 columns) ----
.Lc:
    cmp  %r12, %r10
    jae  .Lcdone
    vxorps %xmm0, %xmm0, %xmm0
    mov  %r8,  %rax
    xor  %r11, %r11
.Lck:
    cmp  %rsi, %r11
    jae  .Lckdone
    movsd  (%rcx,%r11,8), %xmm1    # M1[i][k]
    mulsd  (%rax,%r10),   %xmm1    # * M2[k][j]
    addsd  %xmm1, %xmm0
    add  %r12, %rax
    inc  %r11
    jmp  .Lck
.Lckdone:
    movsd  %xmm0, (%r9,%r10)
    add  $8, %r10
    jmp  .Lc
.Lcdone:

    add  %r13, %rcx                # M1 -> next row
    add  %r12, %r9                 # out -> next row
    dec  %rdi
    jnz  .Lrow

    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
