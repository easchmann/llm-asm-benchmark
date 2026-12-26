# x86-64 (System V) implementation of:
#   double cg(long nx, long ny, long nz, long iters,
#             const double *b, double *x, double *work)
#
# All arithmetic is done in-process; no external calls are made.

    .text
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

    # r12 = nx, r13 = ny, r14 = nz
    movq  %rdi, %r12
    movq  %rsi, %r13
    movq  %rdx, %r14
    movq  %rcx, 8(%rsp)          # iters
    movq  %r8 , 16(%rsp)         # b
    movq  %r9 , 24(%rsp)         # x

    # n = nx*ny*nz
    movq  %r12, %rax
    imulq %r13, %rax
    imulq %r14, %rax
    movq  %rax, 0(%rsp)          # n
    movq  %rax, %r15             # n

    # r = work ; p = work + n ; q = work + 2n
    movq  128(%rsp), %rax        # work (7th arg)
    movq  %rax, 40(%rsp)         # r
    leaq  (%rax,%r15,8), %rcx
    movq  %rcx, 48(%rsp)         # p
    leaq  (%rcx,%r15,8), %rdx
    movq  %rdx, 56(%rsp)         # q

    # ---- apply(nx, ny, nz, x, q) ----
    movq  %r12, %rdi
    movq  %r13, %rsi
    movq  %r14, %rdx
    movq  24(%rsp), %rcx         # u = x
    movq  56(%rsp), %r8          # v = q
    call  .Lapply

    # ---- r[] = b[] - q[] ; p[] = r[] ----
    movq  16(%rsp), %r9          # b
    movq  56(%rsp), %rdi         # q
    movq  40(%rsp), %rdx         # r
    movq  48(%rsp), %rsi         # p
    movq  %r15, %r8
    shrq  $2, %r8
    testq %r8, %r8
    jz    .Lcg_init_tail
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

    # ---- rr = dot(n, r, r) ----
    movq  %r15, %rdi
    movq  40(%rsp), %rsi
    movq  40(%rsp), %rdx
    call  .Ldot
    vmovsd %xmm0, 32(%rsp)       # rr

    movq  8(%rsp), %rbx          # iters loop counter

    .p2align 4
.Lcg_iter:
    testq %rbx, %rbx
    jz    .Lcg_done
    decq  %rbx

    # ---- apply(nx, ny, nz, p, q) ----
    movq  %r12, %rdi
    movq  %r13, %rsi
    movq  %r14, %rdx
    movq  48(%rsp), %rcx         # p
    movq  56(%rsp), %r8          # q
    call  .Lapply

    # ---- denom = dot(n, p, q) ; alpha = rr / denom ----
    movq  %r15, %rdi
    movq  48(%rsp), %rsi
    movq  56(%rsp), %rdx
    call  .Ldot
    vmovsd 32(%rsp), %xmm1       # rr
    vdivsd %xmm0, %xmm1, %xmm2   # alpha = rr / denom
    vmovsd %xmm2, 64(%rsp)
    vbroadcastsd 64(%rsp), %ymm8 # alpha (4 lanes)

    # ---- x += alpha*p ; r -= alpha*q ----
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

    # ---- rr_new = dot(n, r, r) ; beta = rr_new / rr ----
    movq  %r15, %rdi
    movq  40(%rsp), %rsi
    movq  40(%rsp), %rdx
    call  .Ldot
    vmovsd 32(%rsp), %xmm1       # rr
    vdivsd %xmm1, %xmm0, %xmm2   # beta = rr_new / rr
    vmovsd %xmm0, 32(%rsp)       # rr = rr_new
    vmovsd %xmm2, 64(%rsp)       # beta
    vbroadcastsd 64(%rsp), %ymm9

    # ---- p = r + beta*p ----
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
    vmovsd 32(%rsp), %xmm0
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


# ------------------------------------------------------------------
# dot(n, a, b) : rdi = n, rsi = a, rdx = b ; result in xmm0
# ------------------------------------------------------------------
    .p2align 4
.Ldot:
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    xorq   %rcx, %rcx
    movq   %rdi, %r8
    shrq   $4, %r8
    testq  %r8, %r8
    jz     .Ldot_mid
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

    addq   $16, %rcx
    decq   %r8
    jnz    .Ldot16
.Ldot_mid:
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    .p2align 4
.Ldot4chk:
    movq   %rdi, %r8
    subq   %rcx, %r8
    cmpq   $4, %r8
    jb     .Ldot_scal
    vmovupd (%rsi,%rcx,8), %ymm4
    vmovupd (%rdx,%rcx,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq   $4, %rcx
    jmp    .Ldot4chk
.Ldot_scal:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ldot_tl:
    cmpq   %rcx, %rdi
    je     .Ldot_done
    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq   %rcx
    jmp    .Ldot_tl
.Ldot_done:
    ret


# ------------------------------------------------------------------
# apply(nx, ny, nz, u, v)
#   rdi = nx, rsi = ny, rdx = nz, rcx = u, r8 = v
# Preserves callee-saved registers; clobbers all caller-saved.
#
# Registers:
#   r14 = nx       r15 = ny      r9 = nz      r10 = ny*nz
#   r12 = -ny*nz   r13 = -nz     rdi = v-u (delta)
#   r8  = source row start       r11 = dest row start
#   ymm4 = i- mask, ymm5 = i+ mask, ymm6 = j- mask, ymm7 = j+ mask
# ------------------------------------------------------------------
    .p2align 4
.Lapply:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r14             # nx
    movq  %rsi, %r15             # ny
    movq  %rdx, %r9              # nz
    movq  %rdx, %r13
    negq  %r13                   # -nz
    movq  %rsi, %r10
    imulq %rdx, %r10             # nyz = ny*nz
    movq  %r10, %r12
    negq  %r12                   # -nyz
    subq  %rcx, %rdi             # delta = v - u
    movq  %rcx, %r8              # source row pointer (S)

    xorq  %rbx, %rbx             # i = 0
    .p2align 4
.Lap_i:
    # i minus neighbour mask
    vpxor    %ymm4, %ymm4, %ymm4
    testq    %rbx, %rbx
    jz       .Lap_im_ok
    vpcmpeqd %ymm4, %ymm4, %ymm4
.Lap_im_ok:
    # i plus neighbour mask (i < nx-1)
    vpxor    %ymm5, %ymm5, %ymm5
    leaq     -1(%r14), %rax
    cmpq     %rax, %rbx
    jge      .Lap_ip_ok
    vpcmpeqd %ymm5, %ymm5, %ymm5
.Lap_ip_ok:
    xorq  %rbp, %rbp            # j = 0
    .p2align 4
.Lap_j:
    # j minus neighbour mask
    vpxor    %ymm6, %ymm6, %ymm6
    testq    %rbp, %rbp
    jz       .Lap_jm_ok
    vpcmpeqd %ymm6, %ymm6, %ymm6
.Lap_jm_ok:
    # j plus neighbour mask (j < ny-1)
    vpxor    %ymm7, %ymm7, %ymm7
    leaq     -1(%r15), %rax
    cmpq     %rax, %rbp
    jge      .Lap_jp_ok
    vpcmpeqd %ymm7, %ymm7, %ymm7
.Lap_jp_ok:
    leaq  (%r8,%rdi), %r11       # destination row start

    # ---------------- row body ----------------
    cmpq  $2, %r9
    jb    .Lap_row_nz1           # nz == 1 -> single point, no z neighbours

    # ---- k = 0 (has only the k+1 neighbour) ----
    vmovsd (%r8), %xmm0
    vmulsd .LCsix(%rip), %xmm0, %xmm0
    testq %rbx, %rbx
    jz    .Lap_k0_noim
    vmovsd (%r8,%r12,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lap_k0_noim:
    leaq  -1(%r14), %rax
    cmpq  %rax, %rbx
    jge   .Lap_k0_noip
    vmovsd (%r8,%r10,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lap_k0_noip:
    testq %rbp, %rbp
    jz    .Lap_k0_nojm
    vmovsd (%r8,%r13,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lap_k0_nojm:
    leaq  -1(%r15), %rax
    cmpq  %rax, %rbp
    jge   .Lap_k0_nojp
    vmovsd (%r8,%r9,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lap_k0_nojp:
    vmovsd 8(%r8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r11)

    # ---- k = nz-1 (has only the k-1 neighbour) ----
    leaq  -8(%r8,%r9,8), %rax    # &u[nz-1]
    leaq  -8(%r11,%r9,8), %rdx   # &v[nz-1]
    vmovsd (%rax), %xmm0
    vmulsd .LCsix(%rip), %xmm0, %xmm0
    testq %rbx, %rbx
    jz    .Lap_kn_noim
    vmovsd (%rax,%r12,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lap_kn_noim:
    leaq  -1(%r14), %rcx
    cmpq  %rcx, %rbx
    jge   .Lap_kn_noip
    vmovsd (%rax,%r10,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lap_kn_noip:
    testq %rbp, %rbp
    jz    .Lap_kn_nojm
    vmovsd (%rax,%r13,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lap_kn_nojm:
    leaq  -1(%r15), %rcx
    cmpq  %rcx, %rbp
    jge   .Lap_kn_nojp
    vmovsd (%rax,%r9,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lap_kn_nojp:
    vmovsd -8(%rax), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx)

    # ---- k = 1 .. nz-2 : vector body + scalar tail ----
    leaq  -2(%r9), %rdx          # nz - 2 (number of interior points)
    movq  %rdx, %rsi
    shrq  $2, %rsi               # number of full 4-point groups
    andq  $3, %rdx               # scalar tail count
    leaq  8(%r8), %rax           # &u[1]
    leaq  8(%r11), %rcx          # &v[1]
    testq %rsi, %rsi
    jz    .Lap_tail
    .p2align 4
.Lap_vec:
    vmovupd (%rax), %ymm0
    vmulpd  .LCsix(%rip), %ymm0, %ymm0
    vmaskmovpd (%rax,%r12,8), %ymm4, %ymm1   # i > 0
    vsubpd  %ymm1, %ymm0, %ymm0
    vmaskmovpd (%rax,%r10,8), %ymm5, %ymm1   # i < nx-1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmaskmovpd (%rax,%r13,8), %ymm6, %ymm1   # j > 0
    vsubpd  %ymm1, %ymm0, %ymm0
    vmaskmovpd (%rax,%r9,8), %ymm7, %ymm1    # j < ny-1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd -8(%rax), %ymm1                  # k > 0
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rax), %ymm1                   # k < nz-1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq   $32, %rax
    addq   $32, %rcx
    decq   %rsi
    jnz    .Lap_vec

.Lap_tail:
    testq %rdx, %rdx
    jz    .Lap_row_end
    .p2align 4
.Lap_tail_loop:
    vmovsd (%rax), %xmm0
    vmulsd .LCsix(%rip), %xmm0, %xmm0
    testq %rbx, %rbx
    jz    .Lap_tl_noim
    vmovsd (%rax,%r12,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lap_tl_noim:
    leaq   -1(%r14), %rsi
    cmpq   %rsi, %rbx
    jge    .Lap_tl_noip
    vmovsd (%rax,%r10,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lap_tl_noip:
    testq  %rbp, %rbp
    jz     .Lap_tl_nojm
    vmovsd (%rax,%r13,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lap_tl_nojm:
    leaq   -1(%r15), %rsi
    cmpq   %rsi, %rbp
    jge    .Lap_tl_nojp
    vmovsd (%rax,%r9,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lap_tl_nojp:
    vmovsd -8(%rax), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%rax), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx)
    addq   $8, %rax
    addq   $8, %rcx
    decq   %rdx
    jnz    .Lap_tail_loop
    jmp    .Lap_row_end

    # ---- nz == 1 : one point, no z neighbours ----
.Lap_row_nz1:
    vmovsd (%r8), %xmm0
    vmulsd .LCsix(%rip), %xmm0, %xmm0
    testq %rbx, %rbx
    jz    .Lap_n1_noim
    vmovsd (%r8,%r12,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lap_n1_noim:
    leaq   -1(%r14), %rax
    cmpq   %rax, %rbx
    jge    .Lap_n1_noip
    vmovsd (%r8,%r10,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lap_n1_noip:
    testq  %rbp, %rbp
    jz     .Lap_n1_nojm
    vmovsd (%r8,%r13,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lap_n1_nojm:
    leaq   -1(%r15), %rax
    cmpq   %rax, %rbp
    jge    .Lap_n1_nojp
    vmovsd (%r8,%r9,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lap_n1_nojp:
    vmovsd %xmm0, (%r11)

    # ---------------- next row / next i ----------------
.Lap_row_end:
    addq  %r9, %r8               # S += nz (next row within this i)
    incq  %rbp
    cmpq  %r15, %rbp
    jl    .Lap_j
    incq  %rbx
    cmpq  %r14, %rbx
    jl    .Lap_i

    vzeroupper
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
