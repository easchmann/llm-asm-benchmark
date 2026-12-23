# ---------------------------------------------------------------------------
# cg(nx, ny, nz, iters, b, x, work)   -- conjugate gradient for the 3D
# 7-point Dirichlet Laplacian.   GNU assembler, AT&T syntax, x86-64 / SysV.
#
# Persistent registers:
#   %rbx  nx          %r12 ny          %r13 nz
#   %r14  n = nx*ny*nz                 %r15 work (== r)
#   %rbp  x
# Stack slots (%rsp is fixed after the prologue):
#   0(%rsp)  b            8(%rsp)  iters
#  16(%rsp)  link (return address of the kernels)
#  24(%rsp)  8*ny*nz      32(%rsp) 8*nz
#  40(%rsp)  i counter    48(%rsp) j counter
#  56(%rsp)  rr           80(%rsp) scratch for dot results
# ---------------------------------------------------------------------------

        .text
        .globl  cg
        .type   cg, @function
cg:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $104, %rsp

        movq    %rdi, %rbx              # nx
        movq    %rsi, %r12              # ny
        movq    %rdx, %r13              # nz
        movq    %rcx, 8(%rsp)           # iters
        movq    %r8, 0(%rsp)            # b
        movq    %r9, %rbp               # x
        movq    160(%rsp), %r15         # work

        # n = nx * ny * nz
        movq    %rbx, %rax
        imulq   %r12, %rax
        imulq   %r13, %rax
        movq    %rax, %r14

        # byte strides
        movq    %r12, %rax
        imulq   %r13, %rax
        leaq    0(,%rax,8), %rcx        # 8*ny*nz
        movq    %rcx, 24(%rsp)
        leaq    0(,%r13,8), %rcx        # 8*nz
        movq    %rcx, 32(%rsp)

        # ------------ apply(x -> q) ------------
        movq    %rbp, %r8               # u = x
        leaq    (%r15,%r14,8), %r9
        leaq    (%r9,%r14,8), %r9       # v = q = work + 2n
        leaq    .Lcont_init(%rip), %rax
        movq    %rax, 16(%rsp)
        jmp     .Lapply
.Lcont_init:

        # ---- r[i] = b[i] - q[i]; p[i] = r[i] ----
        movq    0(%rsp), %rax           # b
        movq    %r15, %rcx              # r
        leaq    (%r15,%r14,8), %rdx     # p
        leaq    (%rdx,%r14,8), %rsi     # q
        movq    %r14, %rdi
        movq    %rdi, %r8
        shrq    $2, %r8
        testq   %r8, %r8
        jz      .Linit_tail
.Linit_vec:
        vmovupd (%rax), %ymm0
        vsubpd  (%rsi), %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)
        vmovupd %ymm0, (%rdx)
        addq    $32, %rax
        addq    $32, %rcx
        addq    $32, %rdx
        addq    $32, %rsi
        decq    %r8
        jnz     .Linit_vec
.Linit_tail:
        andq    $3, %rdi
        jz      .Linit_done
.Linit_loop:
        vmovsd  (%rax), %xmm0
        vsubsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)
        vmovsd  %xmm0, (%rdx)
        addq    $8, %rax
        addq    $8, %rcx
        addq    $8, %rdx
        addq    $8, %rsi
        decq    %rdi
        jnz     .Linit_loop
.Linit_done:

        # ---- rr = dot(n, r, r) ----
        movq    %r15, %r8
        movq    %r15, %r9
        leaq    .Lcont_dot(%rip), %rax
        movq    %rax, 16(%rsp)
        jmp     .Ldot
.Lcont_dot:
        vmovsd  %xmm0, 56(%rsp)         # rr

        # ================= main CG loop =================
.Lloop:
        cmpq    $0, 8(%rsp)
        je      .Ldone
        decq    8(%rsp)

        # ---- apply(p -> q) ----
        leaq    (%r15,%r14,8), %r8      # p
        leaq    (%r8,%r14,8), %r9       # q
        leaq    .Lcont_ap(%rip), %rax
        movq    %rax, 16(%rsp)
        jmp     .Lapply
.Lcont_ap:

        # ---- dpq = dot(n, p, q) ----
        leaq    (%r15,%r14,8), %r8
        leaq    (%r8,%r14,8), %r9
        leaq    .Lcont_dpq(%rip), %rax
        movq    %rax, 16(%rsp)
        jmp     .Ldot
.Lcont_dpq:
        vmovsd  %xmm0, 80(%rsp)         # dot(p,q)

        # ---- alpha = rr / dot(p,q) ----
        vmovsd  56(%rsp), %xmm1
        vdivsd  80(%rsp), %xmm1, %xmm1
        vbroadcastsd %xmm1, %ymm5       # alpha broadcast

        # ---- x[i] += alpha*p[i]; r[i] -= alpha*q[i] ----
        movq    %rbp, %rax              # x
        movq    %r15, %rcx              # r
        leaq    (%r15,%r14,8), %rdx     # p
        leaq    (%rdx,%r14,8), %rsi     # q
        movq    %r14, %rdi
        movq    %rdi, %r8
        shrq    $2, %r8
        testq   %r8, %r8
        jz      .Lupd_tail
.Lupd_vec:
        vmovupd (%rdx), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vaddpd  (%rax), %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm5, %ymm1, %ymm1
        vmovupd (%rcx), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rcx)
        addq    $32, %rax
        addq    $32, %rcx
        addq    $32, %rdx
        addq    $32, %rsi
        decq    %r8
        jnz     .Lupd_vec
.Lupd_tail:
        andq    $3, %rdi
        jz      .Lupd_done
.Lupd_loop:
        vmovsd  (%rdx), %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vaddsd  (%rax), %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm5, %xmm1, %xmm1
        vmovsd  (%rcx), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx)
        addq    $8, %rax
        addq    $8, %rcx
        addq    $8, %rdx
        addq    $8, %rsi
        decq    %rdi
        jnz     .Lupd_loop
.Lupd_done:

        # ---- rr_new = dot(n, r, r) ----
        movq    %r15, %r8
        movq    %r15, %r9
        leaq    .Lcont_dot2(%rip), %rax
        movq    %rax, 16(%rsp)
        jmp     .Ldot
.Lcont_dot2:
        # ---- beta = rr_new / rr; rr = rr_new ----
        vmovsd  56(%rsp), %xmm1         # rr
        vmovsd  %xmm0, 80(%rsp)         # rr_new
        vdivsd  %xmm1, %xmm0, %xmm2     # beta
        vmovsd  %xmm0, 56(%rsp)         # rr = rr_new
        vbroadcastsd %xmm2, %ymm4       # beta broadcast

        # ---- p[i] = r[i] + beta*p[i] ----
        movq    %r15, %rcx              # r
        leaq    (%r15,%r14,8), %rdx     # p
        movq    %r14, %rdi
        movq    %rdi, %r8
        shrq    $2, %r8
        testq   %r8, %r8
        jz      .Lpupd_tail
.Lpupd_vec:
        vmovupd (%rdx), %ymm0
        vmulpd  %ymm4, %ymm0, %ymm0
        vaddpd  (%rcx), %ymm0, %ymm0
        vmovupd %ymm0, (%rdx)
        addq    $32, %rcx
        addq    $32, %rdx
        decq    %r8
        jnz     .Lpupd_vec
.Lpupd_tail:
        andq    $3, %rdi
        jz      .Lpupd_done
.Lpupd_loop:
        vmovsd  (%rdx), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vaddsd  (%rcx), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)
        addq    $8, %rcx
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lpupd_loop
.Lpupd_done:
        jmp     .Lloop

.Ldone:
        vmovsd  56(%rsp), %xmm0         # return rr
        addq    $104, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

# ===========================================================================
# apply kernel:  v = A*u
#   in : %r8 = u base, %r9 = v base, %rbx = nx, %r12 = ny, %r13 = nz
#        24(%rsp) = 8*ny*nz, 32(%rsp) = 8*nz
#   out: v filled, returns with an indirect jump through 16(%rsp)
#   clobbers: %rax %rcx %rdx %rsi %rdi %r10 %r11, ymm
# ===========================================================================
.Lapply:
        leaq    .Lzero(%rip), %rdi
        vbroadcastsd .Lsix(%rip), %ymm7
        movq    $0, 40(%rsp)            # i = 0
        movq    $0, 48(%rsp)            # j = 0

.Lap_row:
        # neighbours in the i and j directions (missing -> &zero)
        movq    %r8, %r10               # u[i-1,j,*]
        subq    24(%rsp), %r10
        cmpq    $0, 40(%rsp)
        cmoveq  %rdi, %r10

        movq    %r8, %r11               # u[i+1,j,*]
        addq    24(%rsp), %r11
        movq    40(%rsp), %rax
        incq    %rax
        cmpq    %rbx, %rax
        cmovaeq %rdi, %r11

        movq    %r8, %rax               # u[i,j-1,*]
        subq    32(%rsp), %rax
        cmpq    $0, 48(%rsp)
        cmoveq  %rdi, %rax

        movq    %r8, %rsi               # u[i,j+1,*]
        addq    32(%rsp), %rsi
        movq    48(%rsp), %rcx
        incq    %rcx
        cmpq    %r12, %rcx
        cmovaeq %rdi, %rsi

        cmpq    $1, %r13
        je      .Lap_row_one

        # ---- k = 0 (no left neighbour) ----
        vmovsd  (%r8), %xmm0
        vmulsd  .Lsix(%rip), %xmm0, %xmm0
        vsubsd  (%r10), %xmm0, %xmm0
        vsubsd  (%r11), %xmm0, %xmm0
        vsubsd  (%rax), %xmm0, %xmm0
        vsubsd  (%rsi), %xmm0, %xmm0
        vsubsd  (%rdi), %xmm0, %xmm0
        vsubsd  8(%r8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %r11
        addq    $8, %rax
        addq    $8, %rsi

        # ---- k = 1 .. nz-2 ----
        movq    %r13, %rcx
        subq    $2, %rcx
        movq    %rcx, %rdx
        andq    $3, %rdx
        shrq    $2, %rcx
        testq   %rcx, %rcx
        jz      .Lap_mid_rem
.Lap_mid_vec:
        vmovupd (%r8), %ymm0
        vmulpd  %ymm7, %ymm0, %ymm0
        vsubpd  (%r10), %ymm0, %ymm0
        vsubpd  (%r11), %ymm0, %ymm0
        vsubpd  (%rax), %ymm0, %ymm0
        vsubpd  (%rsi), %ymm0, %ymm0
        vsubpd  -8(%r8), %ymm0, %ymm0
        vsubpd  32(%r8), %ymm0, %ymm0
        vmovupd %ymm0, (%r9)
        addq    $32, %r8
        addq    $32, %r9
        addq    $32, %r10
        addq    $32, %r11
        addq    $32, %rax
        addq    $32, %rsi
        decq    %rcx
        jnz     .Lap_mid_vec
.Lap_mid_rem:
        testq   %rdx, %rdx
        jz      .Lap_last
.Lap_mid_loop:
        vmovsd  (%r8), %xmm0
        vmulsd  .Lsix(%rip), %xmm0, %xmm0
        vsubsd  (%r10), %xmm0, %xmm0
        vsubsd  (%r11), %xmm0, %xmm0
        vsubsd  (%rax), %xmm0, %xmm0
        vsubsd  (%rsi), %xmm0, %xmm0
        vsubsd  -8(%r8), %xmm0, %xmm0
        vsubsd  8(%r8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %r11
        addq    $8, %rax
        addq    $8, %rsi
        decq    %rdx
        jnz     .Lap_mid_loop

        # ---- k = nz-1 (no right neighbour) ----
.Lap_last:
        vmovsd  (%r8), %xmm0
        vmulsd  .Lsix(%rip), %xmm0, %xmm0
        vsubsd  (%r10), %xmm0, %xmm0
        vsubsd  (%r11), %xmm0, %xmm0
        vsubsd  (%rax), %xmm0, %xmm0
        vsubsd  (%rsi), %xmm0, %xmm0
        vsubsd  -8(%r8), %xmm0, %xmm0
        vsubsd  (%rdi), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        addq    $8, %r8
        addq    $8, %r9
        jmp     .Lap_row_next

        # ---- rows with nz == 1 ----
.Lap_row_one:
        vmovsd  (%r8), %xmm0
        vmulsd  .Lsix(%rip), %xmm0, %xmm0
        vsubsd  (%r10), %xmm0, %xmm0
        vsubsd  (%r11), %xmm0, %xmm0
        vsubsd  (%rax), %xmm0, %xmm0
        vsubsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        addq    $8, %r8
        addq    $8, %r9

.Lap_row_next:
        incq    48(%rsp)
        movq    48(%rsp), %rcx
        cmpq    %r12, %rcx
        jb      .Lap_row
        movq    $0, 48(%rsp)
        incq    40(%rsp)
        movq    40(%rsp), %rcx
        cmpq    %rbx, %rcx
        jb      .Lap_row
        jmp     *16(%rsp)

# ===========================================================================
# dot kernel:  sum_i a[i]*b[i]
#   in : %r8 = a base, %r9 = b base, %r14 = n
#   out: %xmm0 = sum, returns through 16(%rsp)
# ===========================================================================
.Ldot:
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %xmm5, %xmm5, %xmm5
        movq    %r14, %rcx
        movq    %rcx, %rdx
        shrq    $3, %rcx
        andq    $7, %rdx
        testq   %rcx, %rcx
        jz      .Ldot_tail
.Ldot_vec:
        vmovupd (%r8), %ymm0
        vmulpd  (%r9), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd 32(%r8), %ymm0
        vmulpd  32(%r9), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2
        addq    $64, %r8
        addq    $64, %r9
        decq    %rcx
        jnz     .Ldot_vec
.Ldot_tail:
        testq   %rdx, %rdx
        jz      .Ldot_sum
.Ldot_loop:
        vmovsd  (%r8), %xmm0
        vmulsd  (%r9), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm5, %xmm5
        addq    $8, %r8
        addq    $8, %r9
        decq    %rdx
        jnz     .Ldot_loop
.Ldot_sum:
        vextractf128 $1, %ymm1, %xmm0
        vaddpd  %xmm0, %xmm1, %xmm1
        vextractf128 $1, %ymm2, %xmm0
        vaddpd  %xmm0, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vpermilpd $1, %xmm1, %xmm0
        vaddsd  %xmm0, %xmm1, %xmm0
        vaddsd  %xmm5, %xmm0, %xmm0
        jmp     *16(%rsp)

        .size   cg, .-cg

        .section .rodata
        .align  32
.Lzero:
        .quad   0, 0, 0, 0
        .quad   0, 0, 0, 0
.Lsix:
        .double 6.0
