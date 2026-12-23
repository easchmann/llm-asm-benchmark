# x86-64 (System V, Linux) implementation of:
#   double cg(long nx, long ny, long nz, long iters,
#             const double *b, double *x, double *work)
#
# Memory layout: b, x : nx*ny*nz doubles, index (i*ny+j)*nz+k
#                work : 3*nx*ny*nz scratch doubles (r, p, q)
#
# Uses SSE2/AVX/AVX2 only.  Makes no external calls.

    .text

# =====================================================================
# double cg(nx, ny, nz, iters, b, x, work)
#   rdi=nx rsi=ny rdx=nz rcx=iters r8=b r9=x ; work at 8(%rsp_entry)
#
# stack frame:  0(%rsp)=n   8(%rsp)=iters  16(%rsp)=b   24(%rsp)=x
#              32(%rsp)=rr  40(%rsp)=r     48(%rsp)=p   56(%rsp)=q
#              64(%rsp)=alpha/beta
# =====================================================================
    .p2align 4
    .globl cg
    .type cg, @function
cg:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $72, %rsp

    movq  %rdi, %r12             # nx
    movq  %rsi, %r13             # ny
    movq  %rdx, %r14             # nz
    movq  %rcx, 8(%rsp)          # iters
    movq  %r8 , 16(%rsp)         # b
    movq  %r9 , 24(%rsp)         # x

    # n = nx*ny*nz
    movq  %r12, %rax
    imulq %r13, %rax
    imulq %r14, %rax
    movq  %rax, 0(%rsp)          # n
    movq  %rax, %r15             # n

    # r = work ; p = work + n ; q = work + 2*n
    movq  128(%rsp), %rax        # work (7th argument)
    movq  %rax, 40(%rsp)         # r
    leaq  (%rax,%r15,8), %rcx
    movq  %rcx, 48(%rsp)         # p
    leaq  (%rcx,%r15,8), %rdx
    movq  %rdx, 56(%rsp)         # q

    # ---------------- apply(nx, ny, nz, x, q) ----------------
    movq  %r12, %rdi
    movq  %r13, %rsi
    movq  %r14, %rdx
    movq  24(%rsp), %rcx         # u = x
    movq  56(%rsp), %r8          # v = q
    call  .Lapply

    # ---------------- r[] = b[] - q[] ; p[] = r[] ----------------
    movq  16(%rsp), %r9          # b
    movq  56(%rsp), %rdi         # q
    movq  40(%rsp), %rdx         # r
    movq  48(%rsp), %rsi         # p
    movq  %r15, %r8
    shrq  $2, %r8
    testq %r8, %r8
    jz    .Lcg_init_tail
    .p2align 4
.Lcg_init4:
    vmovupd (%r9), %ymm0
    vsubpd  (%rdi), %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    vmovupd %ymm0, (%rsi)
    addq  $32, %r9
    addq  $32, %rdi
    addq  $32, %rdx
    addq  $32, %rsi
    decq  %r8
    jnz   .Lcg_init4
.Lcg_init_tail:
    movq  %r15, %r8
    andq  $3, %r8
.Lcg_init_tl:
    testq %r8, %r8
    jz    .Lcg_init_done
    vmovsd (%r9), %xmm0
    vsubsd (%rdi), %xmm0, %xmm0
    vmovsd %xmm0, (%rdx)
    vmovsd %xmm0, (%rsi)
    addq  $8, %r9
    addq  $8, %rdi
    addq  $8, %rdx
    addq  $8, %rsi
    decq  %r8
    jmp   .Lcg_init_tl
.Lcg_init_done:

    # ---------------- rr = dot(n, r, r) ----------------
    movq  %r15, %rdi
    movq  40(%rsp), %rsi
    movq  40(%rsp), %rdx
    call  .Ldot
    vmovsd %xmm0, 32(%rsp)       # rr

    movq  8(%rsp), %rbx          # iters

    .p2align 4
.Lcg_iter:
    testq %rbx, %rbx
    jz    .Lcg_done
    decq  %rbx

    # ---------------- apply(nx, ny, nz, p, q) ----------------
    movq  %r12, %rdi
    movq  %r13, %rsi
    movq  %r14, %rdx
    movq  48(%rsp), %rcx         # u = p
    movq  56(%rsp), %r8          # v = q
    call  .Lapply

    # ---------------- alpha = rr / dot(n, p, q) ----------------
    movq  %r15, %rdi
    movq  48(%rsp), %rsi
    movq  56(%rsp), %rdx
    call  .Ldot
    vmovsd 32(%rsp), %xmm1       # rr
    vdivsd %xmm0, %xmm1, %xmm2   # alpha = rr / denom
    vmovsd %xmm2, 64(%rsp)
    vbroadcastsd 64(%rsp), %ymm8 # alpha (4 lanes)

    # ---------------- x += alpha*p ; r -= alpha*q ----------------
    movq  24(%rsp), %r9          # x
    movq  48(%rsp), %rdi         # p
    movq  40(%rsp), %rdx         # r
    movq  56(%rsp), %rsi         # q
    movq  %r15, %r8
    shrq  $2, %r8
    testq %r8, %r8
    jz    .Lcg_up_tail
    .p2align 4
.Lcg_up4:
    vmovupd (%r9), %ymm0
    vmovupd (%rdi), %ymm1
    vmulpd  %ymm8, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)

    vmovupd (%rdx), %ymm0
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm8, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)

    addq  $32, %r9
    addq  $32, %rdi
    addq  $32, %rdx
    addq  $32, %rsi
    decq  %r8
    jnz   .Lcg_up4
.Lcg_up_tail:
    movq  %r15, %r8
    andq  $3, %r8
.Lcg_up_tl:
    testq %r8, %r8
    jz    .Lcg_up_done
    vmovsd (%r9), %xmm0
    vmovsd (%rdi), %xmm1
    vmulsd 64(%rsp), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r9)

    vmovsd (%rdx), %xmm0
    vmovsd (%rsi), %xmm1
    vmulsd 64(%rsp), %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx)

    addq  $8, %r9
    addq  $8, %rdi
    addq  $8, %rdx
    addq  $8, %rsi
    decq  %r8
    jmp   .Lcg_up_tl
.Lcg_up_done:

    # ---------------- rr_new = dot(n,r,r) ; beta = rr_new/rr ----------------
    movq  %r15, %rdi
    movq  40(%rsp), %rsi
    movq  40(%rsp), %rdx
    call  .Ldot
    vmovsd 32(%rsp), %xmm1       # rr
    vdivsd %xmm1, %xmm0, %xmm2   # beta = rr_new / rr
    vmovsd %xmm0, 32(%rsp)       # rr = rr_new
    vmovsd %xmm2, 64(%rsp)       # beta
    vbroadcastsd 64(%rsp), %ymm9

    # ---------------- p = r + beta*p ----------------
    movq  40(%rsp), %rdi         # r
    movq  48(%rsp), %rsi         # p
    movq  %r15, %r8
    shrq  $2, %r8
    testq %r8, %r8
    jz    .Lcg_pup_tail
    .p2align 4
.Lcg_pup4:
    vmovupd (%rdi), %ymm0
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm9, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq  $32, %rdi
    addq  $32, %rsi
    decq  %r8
    jnz   .Lcg_pup4
.Lcg_pup_tail:
    movq  %r15, %r8
    andq  $3, %r8
.Lcg_pup_tl:
    testq %r8, %r8
    jz    .Lcg_pup_done
    vmovsd (%rdi), %xmm0
    vmovsd (%rsi), %xmm1
    vmulsd 64(%rsp), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
    addq  $8, %rdi
    addq  $8, %rsi
    decq  %r8
    jmp   .Lcg_pup_tl
.Lcg_pup_done:
    jmp   .Lcg_iter

.Lcg_done:
    vmovsd 32(%rsp), %xmm0       # return rr
    vzeroupper
    addq  $72, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
    .size cg, .-cg


# =====================================================================
# dot(n, a, b) : rdi = n, rsi = a, rdx = b ; result in xmm0
# Clobbers caller-saved registers only.
# =====================================================================
    .p2align 4
.Ldot:
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3
    xorq    %rcx, %rcx
    movq    %rdi, %r8
    shrq    $4, %r8
    testq   %r8, %r8
    jz      .Ldot_chk4
    .p2align 4
.Ldot16:
    vmovupd (%rsi,%rcx,8), %ymm4
    vmovupd (%rdx,%rcx,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi,%rcx,8), %ymm4
    vmovupd 32(%rdx,%rcx,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi,%rcx,8), %ymm4
    vmovupd 64(%rdx,%rcx,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi,%rcx,8), %ymm4
    vmovupd 96(%rdx,%rcx,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $16, %rcx
    decq    %r8
    jnz     .Ldot16
.Ldot_chk4:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    .p2align 4
.Ldot4:
    movq    %rdi, %r8
    subq    %rcx, %r8
    cmpq    $4, %r8
    jb      .Ldot_more
    vmovupd (%rsi,%rcx,8), %ymm4
    vmovupd (%rdx,%rcx,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .Ldot4
.Ldot_more:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    .p2align 4
.Ldot_tl:
    cmpq    %rcx, %rdi
    jbe     .Ldot_done
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Ldot_tl
.Ldot_done:
    ret


# =====================================================================
# apply(nx, ny, nz, u, v) : rdi=nx rsi=ny rdx=nz rcx=u r8=v
#
# clobbers caller-saved registers; preserves rbx,rbp,r12...r15
#
# stack: 0(%rsp) = nyz = ny*nz , 8(%rsp) = delta = v - u (bytes)
#
# regs:
#   r14 = nx  r15 = ny  r9 = nz
#   r8  = source row pointer S           r11 = dest row pointer T
#   r12 = i- offset (0 or -nyz)          r10 = i+ offset (0 or +nyz)
#   r13 = j- offset (0 or -nz)           rdx = j+ offset (0 or +nz)
#   ymm4/ymm5/ymm6/ymm7 = masks (0 or all ones) for those directions
#
# Absent neighbours use offset 0 (a legal address) and a zero mask, so
# every load touches valid memory and the loaded value is exactly 0.0;
# subtracting 0.0 never changes the result.  With the neighbour present
# the mask is all ones (bitwise identity) and the real offset is used.
# =====================================================================
    .p2align 4
.Lapply:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $16, %rsp

    movq  %rdi, %r14             # nx
    movq  %rsi, %r15             # ny
    movq  %rdx, %r9              # nz
    movq  %r15, %rsi
    imulq %r9, %rsi              # rsi = ny*nz
    movq  %rsi, 0(%rsp)          # nyz
    subq  %rcx, %r8              # r8 = v - u  (delta in bytes)
    movq  %r8, 8(%rsp)           # save delta
    movq  %rcx, %r8              # S = source row pointer

    xorq  %rbx, %rbx             # i = 0
    .p2align 4
.Lap_i:
    # ---- i-direction offsets and masks (constant over the whole slab) ----
    xorq  %r12, %r12
    xorq  %r10, %r10
    vpxor %ymm4, %ymm4, %ymm4
    vpxor %ymm5, %ymm5, %ymm5
    testq %rbx, %rbx
    jz    .Lap_im_ok
    movq  0(%rsp), %r12
    negq  %r12                   # -nyz
    vpcmpeqd %ymm4, %ymm4, %ymm4
.Lap_im_ok:
    leaq  -1(%r14), %rax
    cmpq  %rax, %rbx
    jge   .Lap_ip_ok
    movq  0(%rsp), %r10          # +nyz
    vpcmpeqd %ymm5, %ymm5, %ymm5
.Lap_ip_ok:

    xorq  %rbp, %rbp             # j = 0
    .p2align 4
.Lap_j:
    # ---- j-direction offsets and masks (constant over the row) ----
    xorq  %r13, %r13
    xorq  %rdx, %rdx
    vpxor %ymm6, %ymm6, %ymm6
    vpxor %ymm7, %ymm7, %ymm7
    testq %rbp, %rbp
    jz    .Lap_jm_ok
    movq  %r9, %r13
    negq  %r13                   # -nz
    vpcmpeqd %ymm6, %ymm6, %ymm6
.Lap_jm_ok:
    leaq  -1(%r15), %rax
    cmpq  %rax, %rbp
    jge   .Lap_jp_ok
    movq  %r9, %rdx              # +nz
    vpcmpeqd %ymm7, %ymm7, %ymm7
.Lap_jp_ok:

    movq  8(%rsp), %rdi          # delta
    leaq  (%r8,%rdi), %r11       # T = destination row start

    # ================= nz == 1 : one point, no z neighbours ============
    cmpq  $1, %r9
    jne   .Lap_nz_ge2
    vmovsd (%r8), %xmm0
    vmulsd .LCsix(%rip), %xmm0, %xmm0
    vmovsd (%r8,%r12,8), %xmm1
    vandpd %xmm4, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd (%r8,%r10,8), %xmm1
    vandpd %xmm5, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd (%r8,%r13,8), %xmm1
    vandpd %xmm6, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd (%r8,%rdx,8), %xmm1
    vandpd %xmm7, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r11)
    jmp   .Lap_row_end

.Lap_nz_ge2:
    # ======================= k = 0 =====================================
    vmovsd (%r8), %xmm0
    vmulsd .LCsix(%rip), %xmm0, %xmm0
    vmovsd (%r8,%r12,8), %xmm1
    vandpd %xmm4, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd (%r8,%r10,8), %xmm1
    vandpd %xmm5, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd (%r8,%r13,8), %xmm1
    vandpd %xmm6, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd (%r8,%rdx,8), %xmm1
    vandpd %xmm7, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%r8), %xmm1         # k+1 exists because nz >= 2
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r11)

    # ======================= k = nz-1 ==================================
    leaq  -8(%r8,%r9,8), %rax    # &u[nz-1]
    leaq  -8(%r11,%r9,8), %rcx   # &v[nz-1]
    vmovsd (%rax), %xmm0
    vmulsd .LCsix(%rip), %xmm0, %xmm0
    vmovsd (%rax,%r12,8), %xmm1
    vandpd %xmm4, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd (%rax,%r10,8), %xmm1
    vandpd %xmm5, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd (%rax,%r13,8), %xmm1
    vandpd %xmm6, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd (%rax,%rdx,8), %xmm1
    vandpd %xmm7, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd -8(%rax), %xmm1       # k-1 exists because nz >= 2
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx)

    # ================== interior k = 1 .. nz-2 =========================
    movq  %r9, %rsi
    subq  $2, %rsi               # count = nz-2
    jle   .Lap_row_end
    leaq  8(%r8), %rax           # &u[1]
    leaq  8(%r11), %rcx          # &v[1]
    movq  %rsi, %rdi
    shrq  $2, %rdi               # full 4-point groups
    andq  $3, %rsi               # scalar tail elements
    testq %rdi, %rdi
    jz    .Lap_tail
    .p2align 4
.Lap_vec:
    vmovupd (%rax), %ymm0
    vmulpd  .LCsix(%rip), %ymm0, %ymm0
    vmovupd (%rax,%r12,8), %ymm1
    vandpd  %ymm4, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rax,%r10,8), %ymm1
    vandpd  %ymm5, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rax,%r13,8), %ymm1
    vandpd  %ymm6, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rax,%rdx,8), %ymm1
    vandpd  %ymm7, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd -8(%rax), %ymm1      # k-1 neighbours
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rax), %ymm1       # k+1 neighbours
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq   $32, %rax
    addq   $32, %rcx
    decq   %rdi
    jnz    .Lap_vec

    .p2align 4
.Lap_tail:
    testq %rsi, %rsi
    jz    .Lap_row_end
    .p2align 4
.Lap_tail_loop:
    vmovsd (%rax), %xmm0
    vmulsd .LCsix(%rip), %xmm0, %xmm0
    vmovsd (%rax,%r12,8), %xmm1
    vandpd %xmm4, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd (%rax,%r10,8), %xmm1
    vandpd %xmm5, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd (%rax,%r13,8), %xmm1
    vandpd %xmm6, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd (%rax,%rdx,8), %xmm1
    vandpd %xmm7, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd -8(%rax), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%rax), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx)
    addq  $8, %rax
    addq  $8, %rcx
    decq  %rsi
    jnz   .Lap_tail_loop

    # ---------------- next row (j++) / next slab (i++) ----------------
.Lap_row_end:
    addq  %r9, %r8               # S += nz
    incq  %rbp
    cmpq  %r15, %rbp
    jl    .Lap_j
    incq  %rbx
    cmpq  %r14, %rbx
    jl    .Lap_i

    vzeroupper
    addq  $16, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret


    .section .rodata
    .align 32
.LCsix:
    .double 6.0
    .double 6.0
    .double 6.0
    .double 6.0

    .section .note.GNU-stack,"",@progbits
