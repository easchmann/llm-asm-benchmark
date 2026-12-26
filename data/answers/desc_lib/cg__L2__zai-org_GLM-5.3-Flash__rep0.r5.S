# cg: conjugate gradient for the 7-point Laplacian with zero Dirichlet
# boundary on an nx x ny x nz grid.  AVX (4-wide double) implementation.
#
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# rdi = nx, rsi = ny, rdx = nz, rcx = iters, r8 = b, r9 = x, stack = work
#
# work layout (N = nx*ny*nz):
#   work[0..N-1]      = r
#   work[N..2N-1]     = p
#   work[2N..3N-1]    = Ap (scratch)
#
# cg stack frame (after prologue), rsp = L:
#   L+0  : nx
#   L+8  : ny
#   L+16 : nz
#   L+24 : N
#   L+32 : j-stride bytes (nz*8)
#   L+40 : i-stride bytes (ny*nz*8)
#   L+48 : rr = r^T r
#
# Stack layout around calls (cg: 6 pushes = 48, then sub 56 -> L = ret-104):
#   inside cg                : rsp = L
#   inside matvec/dotp entry : rsp = L-8 (call pushed return address)
#   matvec  (6 pushes + sub32): rsp = L-88  => cg frame at rsp+88 .. rsp+128
#   dotp   (no pushes)        : rsp = L-8   => cg frame at rsp+8  .. rsp+48
#
# Internal routines: matvec (rsi=src, rdi=dst) and dotp (rsi,rdi) are
# called only from cg with rsp == L; they preserve rbx,rbp,r12-r15.

    .text
    .globl  cg
    .type   cg, @function

# ---------------------------------------------------------------------------
# VROW im, ip, jm, jp : row body for matvec when the (i-1)-, (i+1)-,
# (j-1)-, (j+1)-neighbour rows exist (1) or do not exist (0).
# Inputs in registers: rsi = src row, rdi = dst row, r13 = nz,
# r8 = (i-1) row, r9 = (i+1) row, r10 = (j-1) row, r11 = (j+1) row
# (only referenced when the corresponding flag is 1).
# Computes dst = A*src for the whole row, then jumps to .Lrowend.
# ---------------------------------------------------------------------------
    .macro VROW im, ip, jm, jp
.Lvar_\im\ip\jm\jp:
    # ---- k = 0 (no left neighbour) ----
    vmovsd (%rsi), %xmm0
    vaddsd %xmm0, %xmm0, %xmm4
    vaddsd %xmm0, %xmm4, %xmm4
    vaddsd %xmm4, %xmm4, %xmm4        # 6*u
    cmp   $1, %r13
    jbe   .Lk0n\@
    vmovsd 8(%rsi), %xmm1
    vsubsd %xmm1, %xmm4, %xmm4        # - u[1]
.Lk0n\@:
.if \im
    vmovsd (%r8), %xmm1
    vsubsd %xmm1, %xmm4, %xmm4
.endif
.if \ip
    vmovsd (%r9), %xmm1
    vsubsd %xmm1, %xmm4, %xmm4
.endif
.if \jm
    vmovsd (%r10), %xmm1
    vsubsd %xmm1, %xmm4, %xmm4
.endif
.if \jp
    vmovsd (%r11), %xmm1
    vsubsd %xmm1, %xmm4, %xmm4
.endif
    vmovsd %xmm4, (%rdi)
    cmp   $1, %r13
    je    .Lvdone\@
    cmp   $2, %r13
    jne   .Lvi\@
    mov   $1, %ecx
    jmp   .Llast\@                    # nz == 2: single interior/last element
.Lvi\@:
    # ---- interior k = 1 .. nz-2, vectorized 4 wide ----
    mov   $1, %ecx
    mov   %r13, %rax
    sub   $4, %rax                    # loop while kk < nz-4
.Lvv\@:
    cmp   %rax, %rcx
    jge   .Lvt\@
    vmovupd (%rsi,%rcx,8), %ymm0      # u[kk..kk+3]
    vmovupd -8(%rsi,%rcx,8), %ymm1    # u[kk-1..kk+2]
    vmovupd 8(%rsi,%rcx,8), %ymm2     # u[kk+1..kk+4]
    vaddpd %ymm0, %ymm0, %ymm4
    vaddpd %ymm0, %ymm4, %ymm4
    vaddpd %ymm4, %ymm4, %ymm4        # 6*u
    vsubpd %ymm1, %ymm4, %ymm4
    vsubpd %ymm2, %ymm4, %ymm4
.if \im
    vmovupd (%r8,%rcx,8), %ymm1
    vsubpd %ymm1, %ymm4, %ymm4
.endif
.if \ip
    vmovupd (%r9,%rcx,8), %ymm1
    vsubpd %ymm1, %ymm4, %ymm4
.endif
.if \jm
    vmovupd (%r10,%rcx,8), %ymm1
    vsubpd %ymm1, %ymm4, %ymm4
.endif
.if \jp
    vmovupd (%r11,%rcx,8), %ymm1
    vsubpd %ymm1, %ymm4, %ymm4
.endif
    vmovupd %ymm4, (%rdi,%rcx,8)
    add   $4, %rcx
    jmp   .Lvv\@
    # ---- scalar tail of the interior ----
.Lvt\@:
    mov   %r13, %rax
    sub   $2, %rax                    # last interior index
.Lvtl\@:
    cmp   %rax, %rcx
    jg    .Lvl\@
    vmovsd (%rsi,%rcx,8), %xmm0
    vmovsd -8(%rsi,%rcx,8), %xmm1
    vmovsd 8(%rsi,%rcx,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm3        # left + right
.if \im
    vmovsd (%r8,%rcx,8), %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
.endif
.if \ip
    vmovsd (%r9,%rcx,8), %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
.endif
.if \jm
    vmovsd (%r10,%rcx,8), %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
.endif
.if \jp
    vmovsd (%r11,%rcx,8), %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
.endif
    vaddsd %xmm0, %xmm0, %xmm4
    vaddsd %xmm0, %xmm4, %xmm4
    vaddsd %xmm4, %xmm4, %xmm4        # 6*u
    vsubsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rdi,%rcx,8)
    inc   %rcx
    jmp   .Lvtl\@
    # ---- k = nz-1 (no right neighbour) ----
.Lvl\@:
    lea   -1(%r13), %rcx
.Llast\@:
    vmovsd (%rsi,%rcx,8), %xmm0
    vmovsd -8(%rsi,%rcx,8), %xmm1     # left neighbour (always exists here)
    vaddsd %xmm0, %xmm0, %xmm4
    vaddsd %xmm0, %xmm4, %xmm4
    vaddsd %xmm4, %xmm4, %xmm4        # 6*u
    vsubsd %xmm1, %xmm4, %xmm4
.if \im
    vmovsd (%r8,%rcx,8), %xmm1
    vsubsd %xmm1, %xmm4, %xmm4
.endif
.if \ip
    vmovsd (%r9,%rcx,8), %xmm1
    vsubsd %xmm1, %xmm4, %xmm4
.endif
.if \jm
    vmovsd (%r10,%rcx,8), %xmm1
    vsubsd %xmm1, %xmm4, %xmm4
.endif
.if \jp
    vmovsd (%r11,%rcx,8), %xmm1
    vsubsd %xmm1, %xmm4, %xmm4
.endif
    vmovsd %xmm4, (%rdi,%rcx,8)
.Lvdone\@:
    jmp   .Lrowend
    .endm

# ---------------------------------------------------------------------------
# matvec : dst = A * src   (7-point Laplacian, zero Dirichlet)
# rsi = src, rdi = dst.  Clobbers rax,rcx,rdx,rsi,rdi,r8-r11, ymm0-ymm4.
# Preserves rbx, rbp, r12-r15.
#
# Stack offsets: matvec is entered with rsp = L-8 (return address at L-8).
# 6 pushes -> rsp = L-56; sub 32 -> rsp = L-88.  Hence cg's frame
# (nx,ny,nz,N,jstr,istr) lives at rsp+88, +96, +104, +112, +120, +128.
# ---------------------------------------------------------------------------
    .p2align 4
matvec:
    push  %rbx
    push  %rbp
    push  %r12
    push  %r13
    push  %r14
    push  %r15
    sub   $32, %rsp                   # 0(%rsp) = src row base, 8(%rsp) = dst row base
    mov   88(%rsp), %r12              # nx
    mov   96(%rsp), %rdx              # ny
    mov   104(%rsp), %r13             # nz
    mov   120(%rsp), %r14             # j-stride bytes
    mov   128(%rsp), %rbp             # i-stride bytes
    mov   %rsi, (%rsp)
    mov   %rdi, 8(%rsp)
    xor   %r15d, %r15d                # i = 0
    xor   %ebx, %ebx                  # j = 0
.Lj_loop:
    mov   (%rsp), %rsi                # src row (i,j)
    mov   8(%rsp), %rdi               # dst row (i,j)
    # (i-1) row
    test  %r15, %r15
    jz    .Lpi0
    mov   %rsi, %r8
    sub   %rbp, %r8
.Lpi0:
    # (i+1) row
    lea   1(%r15), %rax
    cmp   %r12, %rax
    jae   .Lpi1
    mov   %rsi, %r9
    add   %rbp, %r9
.Lpi1:
    # (j-1) row
    test  %rbx, %rbx
    jz    .Lpi2
    mov   %rsi, %r10
    sub   %r14, %r10
.Lpi2:
    # (j+1) row
    lea   1(%rbx), %rax
    cmp   %rdx, %rax
    jae   .Lpi3
    mov   %rsi, %r11
    add   %r14, %r11
.Lpi3:
    # dispatch on which neighbours exist
    xor   %eax, %eax
    test  %r15, %r15
    jz    1f
    or    $8, %eax
1:
    lea   1(%r15), %rcx
    cmp   %r12, %rcx
    jae   2f
    or    $4, %eax
2:
    test  %rbx, %rbx
    jz    3f
    or    $2, %eax
3:
    lea   1(%rbx), %rcx
    cmp   %rdx, %rcx
    jae   4f
    or    $1, %eax
4:
    lea   .Ljtab(%rip), %rcx
    jmp   *(%rcx,%rax,8)

    VROW 0,0,0,0
    VROW 0,0,0,1
    VROW 0,0,1,0
    VROW 0,0,1,1
    VROW 0,1,0,0
    VROW 0,1,0,1
    VROW 0,1,1,0
    VROW 0,1,1,1
    VROW 1,0,0,0
    VROW 1,0,0,1
    VROW 1,0,1,0
    VROW 1,0,1,1
    VROW 1,1,0,0
    VROW 1,1,0,1
    VROW 1,1,1,0
    VROW 1,1,1,1

.Lrowend:
    add   %r14, (%rsp)                # advance row bases
    add   %r14, 8(%rsp)
    inc   %rbx
    cmp   %rdx, %rbx                  # j < ny ?
    jne   .Lj_loop
    mov   %rdx, %rax                  # undo ny*jstr advance, add i-stride
    imul  %r14, %rax
    sub   %rax, (%rsp)
    sub   %rax, 8(%rsp)
    mov   128(%rsp), %rax             # i-stride bytes
    add   %rax, (%rsp)
    add   %rax, 8(%rsp)
    inc   %r15
    cmp   %r12, %r15                  # i < nx ?
    jne   .Lj_loop
    add   $32, %rsp
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbp
    pop   %rbx
    ret

# ---------------------------------------------------------------------------
# dotp : xmm0 = src1 . src2
# rsi, rdi = arrays.  dotp is entered with rsp = L-8 (no pushes),
# so cg's N (at L+24) is at rsp+32.
# Clobbers rax,rcx,rdx, ymm0-ymm3.  Preserves everything else.
# ---------------------------------------------------------------------------
    .p2align 4
dotp:
    mov   32(%rsp), %rcx              # N
    mov   %rcx, %rax
    sub   $3, %rax                    # vector loop while idx < N-3
    vxorpd %ymm0, %ymm0, %ymm0        # 4-lane accumulator
    vxorpd %xmm3, %xmm3, %xmm3        # scalar tail accumulator
    xor   %edx, %edx
.Ld_v:
    cmp   %rax, %rdx
    jge   .Ld_t
    vmovupd (%rsi,%rdx,8), %ymm1
    vmulpd (%rdi,%rdx,8), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add   $4, %rdx
    jmp   .Ld_v
.Ld_t:
    cmp   %rcx, %rdx
    jge   .Ld_red
    vmovsd (%rsi,%rdx,8), %xmm1
    vmulsd (%rdi,%rdx,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    inc   %rdx
    jmp   .Ld_t
.Ld_red:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0        # [l0+h0, l1+h1]
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0        # total
    vaddsd %xmm3, %xmm0, %xmm0
    ret

# ---------------------------------------------------------------------------
# cg
# Stack: entry rsp = R (return address at R, 7th arg "work" at R+8).
# 6 pushes (48) then sub 56 -> rsp = L = R-104 (call sites stay 16-aligned).
# cg frame at L+0..; work pointer at L+112.
# ---------------------------------------------------------------------------
cg:
    push  %r15
    push  %r14
    push  %r13
    push  %r12
    push  %rbp
    push  %rbx
    sub   $56, %rsp

    mov   112(%rsp), %r12             # work
    mov   %rcx, %r15                  # iters
    mov   %r8,  %rbp                  # b
    mov   %r9,  %rbx                  # x
    mov   %rdi, (%rsp)                # nx
    mov   %rsi, 8(%rsp)               # ny
    mov   %rdx, 16(%rsp)              # nz
    mov   %rdi, %r13
    imul  %rsi, %r13
    imul  %rdx, %r13
    mov   %r13, 24(%rsp)              # N
    mov   %rdx, %rax
    shl   $3, %rax
    mov   %rax, 32(%rsp)              # j-stride bytes
    mov   %rsi, %rax
    imul  %rdx, %rax
    shl   $3, %rax
    mov   %rax, 40(%rsp)              # i-stride bytes

    # ---- r0 = b - A*x0   (matvec writes A*x0 into r's buffer, then negate/add) ----
    mov   %rbx, %rsi                  # src = x
    mov   %r12, %rdi                  # dst = work (r region)
    call  matvec
    mov   %rbp, %rsi                  # b
    mov   %r12, %rdi                  # r buffer
    xor   %ecx, %ecx
    mov   %r13, %rax
    sub   $3, %rax
.Lib_v:
    cmp   %rax, %rcx
    jge   .Lib_t
    vmovupd (%rsi,%rcx,8), %ymm0
    vsubpd (%rdi,%rcx,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rcx,8)
    add   $4, %rcx
    jmp   .Lib_v
.Lib_t:
    cmp   %r13, %rcx
    jge   .Lib_d
    vmovsd (%rsi,%rcx,8), %xmm0
    vsubsd (%rdi,%rcx,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%rcx,8)
    inc   %rcx
    jmp   .Lib_t
.Lib_d:

    # ---- p0 = r0 ----
    cld
    mov   %r12, %rsi
    mov   %r13, %rax
    shl   $3, %rax
    lea   (%r12,%rax,1), %rdi
    mov   %r13, %rcx
    rep movsq

    # ---- rr0 = r0 . r0 ----
    mov   %r12, %rsi
    mov   %r12, %rdi
    call  dotp
    vmovsd %xmm0, 48(%rsp)

    test  %r15, %r15
    jz    .Ldone

.Iter:
    # ---- Ap = A*p ----
    mov   %r13, %rax
    shl   $3, %rax                    # rax = 8N bytes
    lea   (%r12,%rax,1), %rsi         # p
    lea   (%r12,%rax,2), %rdi         # Ap
    call  matvec

    # ---- pAp = p . Ap ----
    mov   %r13, %rax
    shl   $3, %rax
    lea   (%r12,%rax,1), %rsi
    lea   (%r12,%rax,2), %rdi
    call  dotp                        # xmm0 = pAp

    # ---- alpha = rr / pAp  (0 if pAp == 0) ----
    vxorpd %xmm2, %xmm2, %xmm2
    vcomisd %xmm2, %xmm0
    jne   .Ladiv
    jp    .Ladiv
    vxorpd %xmm1, %xmm1, %xmm1
    jmp   .Laok
.Ladiv:
    vmovsd 48(%rsp), %xmm1
    vdivsd %xmm0, %xmm1, %xmm1
.Laok:
    vbroadcastsd %xmm1, %ymm2         # ymm2 = alpha

    # ---- x += alpha*p ; r -= alpha*Ap ----
    mov   %r13, %rax
    shl   $3, %rax
    lea   (%r12,%rax,1), %rsi         # p
    lea   (%r12,%rax,2), %rdi         # Ap
    mov   %r13, %rax
    sub   $3, %rax
    xor   %ecx, %ecx
.Lux_v:
    cmp   %rax, %rcx
    jge   .Lux_t
    vmovupd (%rsi,%rcx,8), %ymm0
    vmulpd %ymm2, %ymm0, %ymm0
    vmovupd (%rbx,%rcx,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rbx,%rcx,8)
    vmovupd (%rdi,%rcx,8), %ymm0
    vmulpd %ymm2, %ymm0, %ymm0
    vmovupd (%r12,%rcx,8), %ymm1
    vsubpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r12,%rcx,8)
    add   $4, %rcx
    jmp   .Lux_v
.Lux_t:
    cmp   %r13, %rcx
    jge   .Lux_d
    vmovsd (%rsi,%rcx,8), %xmm0
    vmulsd %xmm2, %xmm0, %xmm0
    vmovsd (%rbx,%rcx,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rbx,%rcx,8)
    vmovsd (%rdi,%rcx,8), %xmm0
    vmulsd %xmm2, %xmm0, %xmm0
    vmovsd (%r12,%rcx,8), %xmm1
    vsubsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r12,%rcx,8)
    inc   %rcx
    jmp   .Lux_t
.Lux_d:

    # ---- rr_new = r . r ----
    mov   %r12, %rsi
    mov   %r12, %rdi
    call  dotp                        # xmm0 = rr_new

    # ---- beta = rr_new / rr_old  (0 if rr_old == 0) ----
    vxorpd %xmm3, %xmm3, %xmm3
    vmovsd 48(%rsp), %xmm4            # rr_old
    vcomisd %xmm3, %xmm4
    jne   .Lbdiv
    jp    .Lbdiv
    vxorpd %xmm1, %xmm1, %xmm1
    jmp   .Lbok
.Lbdiv:
    vdivsd %xmm4, %xmm0, %xmm1        # beta = rr_new / rr_old
.Lbok:
    vmovsd %xmm0, 48(%rsp)            # rr = rr_new
    vbroadcastsd %xmm1, %ymm2         # ymm2 = beta

    # ---- p = r + beta*p ----
    # p lives at work + N (r12 + 8N).  r is read via r12 directly.
    mov   %r13, %rax
    shl   $3, %rax
    lea   (%r12,%rax,1), %rdi         # p = work + N
    mov   %r13, %rax
    sub   $3, %rax
    xor   %ecx, %ecx
.Lpv_v:
    cmp   %rax, %rcx
    jge   .Lpv_t
    vmovupd (%rdi,%rcx,8), %ymm0      # p
    vmulpd %ymm2, %ymm0, %ymm0        # beta*p
    vmovupd (%r12,%rcx,8), %ymm1      # r
    vaddpd %ymm0, %ymm1, %ymm1        # r + beta*p
    vmovupd %ymm1, (%rdi,%rcx,8)
    add   $4, %rcx
    jmp   .Lpv_v
.Lpv_t:
    cmp   %r13, %rcx
    jge   .Lpv_d
    vmovsd (%rdi,%rcx,8), %xmm0
    vmulsd %xmm2, %xmm0, %xmm0
    vmovsd (%r12,%rcx,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rcx,8)
    inc   %rcx
    jmp   .Lpv_t
.Lpv_d:

    dec   %r15
    jnz   .Iter

.Ldone:
    vmovsd 48(%rsp), %xmm0            # return r_iters^T r_iters
    vzeroupper
    add   $56, %rsp
    pop   %rbx
    pop   %rbp
    pop   %r12
    pop   %r13
    pop   %r14
    pop   %r15
    ret

    .size cg, .-cg

# ---------------------------------------------------------------------------
# Jump table for matvec row variants (index bits: 8=(i-1) exists,
# 4=(i+1) exists, 2=(j-1) exists, 1=(j+1) exists).
# ---------------------------------------------------------------------------
    .section .rodata
    .align 8
.Ljtab:
    .quad .Lvar_0000
    .quad .Lvar_0001
    .quad .Lvar_0010
    .quad .Lvar_0011
    .quad .Lvar_0100
    .quad .Lvar_0101
    .quad .Lvar_0110
    .quad .Lvar_0111
    .quad .Lvar_1000
    .quad .Lvar_1001
    .quad .Lvar_1010
    .quad .Lvar_1011
    .quad .Lvar_1100
    .quad .Lvar_1101
    .quad .Lvar_1110
    .quad .Lvar_1111

    .section .note.GNU-stack,"",@progbits
