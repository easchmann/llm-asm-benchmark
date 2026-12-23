# cg: conjugate gradient for the 7-point Laplacian with zero Dirichlet
# boundary on an nx x ny x nz grid.  Uses SSE2 only.
#
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# rdi = nx, rsi = ny, rdx = nz, rcx = iters, r8 = b, r9 = x, [rsp+8] = work
#
# work layout: work[0..N-1]      = r
#              work[N..2N-1]     = p
#              work[2N..3N-1]    = Ap
# with N = nx*ny*nz.

    .text
    .globl  cg
    .type   cg, @function

# ---------------------------------------------------------------------------
# MATVEC src, dst :  dst = A * src   (7-point Laplacian, zero Dirichlet)
# Clobbers: rax, rcx, rdx-free, rsi, rdi, r8, r9, r10, r11, xmm0, xmm1
# Uses stack locals: (%rsp)=nx, 8(%rsp)=ny, 16(%rsp)=nz,
#                    32(%rsp)=j-stride bytes (nz*8), 40(%rsp)=i-stride bytes
# ---------------------------------------------------------------------------
    .macro MATVEC src, dst
    mov   \src, %rsi
    mov   \dst, %rdi
    xor   %r10d, %r10d
.Lmv_i\@:
    cmpq  (%rsp), %r10
    jae   .Lmv_idone\@
    xor   %r11d, %r11d
.Lmv_j\@:
    cmpq  8(%rsp), %r11
    jae   .Lmv_jdone\@
    xor   %ecx, %ecx
.Lmv_k\@:
    cmpq  16(%rsp), %rcx
    jae   .Lmv_kdone\@
    # sum = 6*u
    movsd (%rsi), %xmm0
    addsd %xmm0, %xmm0
    addsd %xmm0, %xmm0
    addsd (%rsi), %xmm0
    addsd (%rsi), %xmm0
    # k-1 neighbour
    test  %rcx, %rcx
    jz    .Lmv_km\@
    movsd -8(%rsi), %xmm1
    subsd %xmm1, %xmm0
.Lmv_km\@:
    # k+1 neighbour
    lea   1(%rcx), %r8
    cmpq  16(%rsp), %r8
    jae   .Lmv_kp\@
    movsd 8(%rsi), %xmm1
    subsd %xmm1, %xmm0
.Lmv_kp\@:
    # j-1 neighbour
    test  %r11, %r11
    jz    .Lmv_jm\@
    mov   32(%rsp), %r8
    neg   %r8
    movsd (%rsi,%r8), %xmm1
    subsd %xmm1, %xmm0
.Lmv_jm\@:
    # j+1 neighbour
    lea   1(%r11), %r8
    cmpq  8(%rsp), %r8
    jae   .Lmv_jp\@
    mov   32(%rsp), %r8
    movsd (%rsi,%r8), %xmm1
    subsd %xmm1, %xmm0
.Lmv_jp\@:
    # i-1 neighbour
    test  %r10, %r10
    jz    .Lmv_im\@
    mov   40(%rsp), %r8
    neg   %r8
    movsd (%rsi,%r8), %xmm1
    subsd %xmm1, %xmm0
.Lmv_im\@:
    # i+1 neighbour
    lea   1(%r10), %r8
    cmpq  (%rsp), %r8
    jae   .Lmv_ip\@
    mov   40(%rsp), %r8
    movsd (%rsi,%r8), %xmm1
    subsd %xmm1, %xmm0
.Lmv_ip\@:
    movsd %xmm0, (%rdi)
    add   $8, %rsi
    add   $8, %rdi
    inc   %rcx
    jmp   .Lmv_k\@
.Lmv_kdone\@:
    inc   %r11
    jmp   .Lmv_j\@
.Lmv_jdone\@:
    inc   %r10
    jmp   .Lmv_i\@
.Lmv_idone\@:
    .endm

# ---------------------------------------------------------------------------
# RESID xreg, breg, dreg :  dst = b - A*x
# Same stack local usage and clobbers as MATVEC.
# ---------------------------------------------------------------------------
    .macro RESID xreg, breg, dreg
    mov   \xreg, %rsi
    mov   \dreg, %rdi
    mov   \breg, %r9
    xor   %r10d, %r10d
.Lrs_i\@:
    cmpq  (%rsp), %r10
    jae   .Lrs_idone\@
    xor   %r11d, %r11d
.Lrs_j\@:
    cmpq  8(%rsp), %r11
    jae   .Lrs_jdone\@
    xor   %ecx, %ecx
.Lrs_k\@:
    cmpq  16(%rsp), %rcx
    jae   .Lrs_kdone\@
    movsd (%rsi), %xmm0
    addsd %xmm0, %xmm0
    addsd %xmm0, %xmm0
    addsd (%rsi), %xmm0
    addsd (%rsi), %xmm0
    test  %rcx, %rcx
    jz    .Lrs_km\@
    movsd -8(%rsi), %xmm1
    subsd %xmm1, %xmm0
.Lrs_km\@:
    lea   1(%rcx), %r8
    cmpq  16(%rsp), %r8
    jae   .Lrs_kp\@
    movsd 8(%rsi), %xmm1
    subsd %xmm1, %xmm0
.Lrs_kp\@:
    test  %r11, %r11
    jz    .Lrs_jm\@
    mov   32(%rsp), %r8
    neg   %r8
    movsd (%rsi,%r8), %xmm1
    subsd %xmm1, %xmm0
.Lrs_jm\@:
    lea   1(%r11), %r8
    cmpq  8(%rsp), %r8
    jae   .Lrs_jp\@
    mov   32(%rsp), %r8
    movsd (%rsi,%r8), %xmm1
    subsd %xmm1, %xmm0
.Lrs_jp\@:
    test  %r10, %r10
    jz    .Lrs_im\@
    mov   40(%rsp), %r8
    neg   %r8
    movsd (%rsi,%r8), %xmm1
    subsd %xmm1, %xmm0
.Lrs_im\@:
    lea   1(%r10), %r8
    cmpq  (%rsp), %r8
    jae   .Lrs_ip\@
    mov   40(%rsp), %r8
    movsd (%rsi,%r8), %xmm1
    subsd %xmm1, %xmm0
.Lrs_ip\@:
    # dst = b - (A x)
    movsd (%r9), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rdi)
    add   $8, %rsi
    add   $8, %rdi
    add   $8, %r9
    inc   %rcx
    jmp   .Lrs_k\@
.Lrs_kdone\@:
    inc   %r11
    jmp   .Lrs_j\@
.Lrs_jdone\@:
    inc   %r10
    jmp   .Lrs_i\@
.Lrs_idone\@:
    .endm

# ---------------------------------------------------------------------------
# DOTP areg, breg :  xmm3 = areg[0..N-1] . breg[0..N-1]   (N in %r13)
# Clobbers: rcx, r8, r9, xmm0, xmm3
# ---------------------------------------------------------------------------
    .macro DOTP areg, breg
    mov   \areg, %r8
    mov   \breg, %r9
    mov   %r13, %rcx
    pxor  %xmm3, %xmm3
.Ldot\@:
    movsd (%r8), %xmm0
    mulsd (%r9), %xmm0
    addsd %xmm0, %xmm3
    add   $8, %r8
    add   $8, %r9
    dec   %rcx
    jnz   .Ldot\@
    .endm

# ---------------------------------------------------------------------------

cg:
    push  %r15
    push  %r14
    push  %r13
    push  %r12
    push  %rbp
    push  %rbx

    mov   56(%rsp), %r12          # work (7th argument)

    sub   $48, %rsp
    # Stack locals:
    #   (%rsp)     = nx
    #   8(%rsp)    = ny
    #   16(%rsp)   = nz
    #   24(%rsp)   = unused
    #   32(%rsp)   = j-stride in bytes (nz*8)
    #   40(%rsp)   = i-stride in bytes (ny*nz*8)
    mov   %rdi, (%rsp)
    mov   %rsi, 8(%rsp)
    mov   %rdx, 16(%rsp)
    mov   %rdi, %r13
    imul  %rsi, %r13
    imul  %rdx, %r13              # r13 = N = nx*ny*nz
    mov   %rdx, %rax
    shl   $3, %rax
    mov   %rax, 32(%rsp)          # j-stride bytes
    mov   %rsi, %rax
    imul  %rdx, %rax
    shl   $3, %rax
    mov   %rax, 40(%rsp)          # i-stride bytes

    mov   %rcx, %r15              # r15 = iters
    mov   %r9,  %rbx              # rbx = x
    mov   %r8,  %rbp              # rbp = b
                                  # r12 = work (r array)
    pxor  %xmm7, %xmm7            # xmm7 = 0.0 (kept for guards)
    pxor  %xmm4, %xmm4            # xmm4 = rr (kept)

    # ---- r0 = b - A*x0   (r at work) --------------------------------------
    RESID %rbx, %rbp, %r12

    # ---- p0 = r0   (p at work + 8N) ---------------------------------------
    cld
    mov   %r12, %rsi
    lea   (%r12,%r13,8), %rdi
    mov   %r13, %rcx
    rep movsq

    # ---- rr = r0 . r0 ------------------------------------------------------
    DOTP  %r12, %r12
    movsd %xmm3, %xmm4

    # ---- CG iterations -----------------------------------------------------
.Iter:
    # Ap = A*p   (Ap at work + 16N)
    lea   (%r12,%r13,8), %r8      # p base
    mov   %r13, %rax
    add   %rax, %rax
    lea   (%r12,%rax,8), %r9      # Ap base
    MATVEC %r8, %r9

    # pAp = p . Ap
    lea   (%r12,%r13,8), %r8
    mov   %r13, %rax
    add   %rax, %rax
    lea   (%r12,%rax,8), %r9
    DOTP  %r8, %r9                # xmm3 = pAp

    # alpha = rr / pAp   (if pAp == 0, use alpha = 0 to stay finite)
    movsd %xmm4, %xmm0
    ucomisd %xmm7, %xmm3
    jne   .Lalpha_div
    jp    .Lalpha_div
    xorps %xmm0, %xmm0
    jmp   .Lalpha_ok
.Lalpha_div:
    divsd %xmm3, %xmm0
.Lalpha_ok:

    # x += alpha*p ;  r -= alpha*Ap
    lea   (%r12,%r13,8), %r8      # p
    mov   %r13, %rax
    add   %rax, %rax
    lea   (%r12,%rax,8), %r9      # Ap
    mov   %rbx, %rsi              # x
    mov   %r12, %rdi              # r
    mov   %r13, %rcx
.Lupdate:
    movsd (%r8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rsi), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rsi)           # x = x + alpha*p
    movsd (%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rdi), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, (%rdi)           # r = r - alpha*Ap
    add   $8, %rsi
    add   $8, %rdi
    add   $8, %r8
    add   $8, %r9
    dec   %rcx
    jnz   .Lupdate

    # rr_new = r . r
    DOTP  %r12, %r12              # xmm3 = rr_new

    # beta = rr_new / rr   (if rr == 0, use beta = 0 to stay finite)
    movsd %xmm3, %xmm0
    ucomisd %xmm7, %xmm4
    jne   .Lbeta_div
    jp    .Lbeta_div
    xorps %xmm0, %xmm0
    jmp   .Lbeta_ok
.Lbeta_div:
    divsd %xmm4, %xmm0
.Lbeta_ok:
    movsd %xmm3, %xmm4            # rr = rr_new

    # p = r + beta*p
    mov   %r12, %rsi              # r
    lea   (%r12,%r13,8), %rdi     # p
    mov   %r13, %rcx
.Lpupd:
    movsd (%rdi), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rsi), %xmm1
    movsd %xmm1, (%rdi)
    add   $8, %rsi
    add   $8, %rdi
    dec   %rcx
    jnz   .Lpupd

    dec   %r15
    jnz   .Iter

    # ---- return r_iters . r_iters ------------------------------------------
    movsd %xmm4, %xmm0
    add   $48, %rsp
    pop   %rbx
    pop   %rbp
    pop   %r12
    pop   %r13
    pop   %r14
    pop   %r15
    ret

    .size cg, .-cg
