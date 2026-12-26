# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# x86-64, System V AMD64 ABI, GNU assembler (AT&T syntax).
# Uses SSE2/AVX only (no AVX-512, no library calls).

        .text
        .globl  cg
        .type   cg, @function
        .p2align 5
cg:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $56, %rsp

        # ---- arguments -------------------------------------------------
        movq    %rdi, %r12              # nx
        movq    %rsi, %r13              # ny
        movq    %rdx, %r14              # nz
        movq    %rcx, %r15              # iters
        movq    %r8, 0(%rsp)            # b
        movq    %r9, 8(%rsp)            # x

        # ---- n = nx*ny*nz ---------------------------------------------
        movq    %r12, %rbx
        imulq   %r13, %rbx
        imulq   %r14, %rbx              # n (kept in %rbx)

        # ---- r = work, p = work+n, q = work+2n -----------------------
        # work was at 8(%rsp) on entry -> 112(%rsp) now
        movq    112(%rsp), %rax
        movq    %rax, 16(%rsp)          # r
        leaq    (%rax,%rbx,8), %rdx
        movq    %rdx, 24(%rsp)          # p
        leaq    (%rdx,%rbx,8), %rdx
        movq    %rdx, 32(%rsp)          # q

        # ---- apply(x, q) ---------------------------------------------
        movq    8(%rsp), %rax           # u = x
        movq    32(%rsp), %rcx          # v = q
        leaq    .La1(%rip), %r11
        pushq   %r11
        jmp     .Lapply
.La1:
        # ---- r[i] = b[i] - q[i];  p[i] = r[i] ------------------------
        movq    0(%rsp), %rdx           # b
        movq    32(%rsp), %rsi          # q
        movq    16(%rsp), %rdi          # r
        movq    24(%rsp), %r8           # p
        movq    %rbx, %r9               # count
        cmpq    $4, %r9
        jb      .Linit_tail
.Linit_vec:
        vmovupd (%rdx), %ymm0
        vmovupd (%rsi), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm0, (%r8)
        addq    $32, %rdx
        addq    $32, %rsi
        addq    $32, %rdi
        addq    $32, %r8
        subq    $4, %r9
        cmpq    $4, %r9
        jae     .Linit_vec
.Linit_tail:
        testq   %r9, %r9
        jz      .Linit_done
.Linit_tail_loop:
        vmovsd  (%rdx), %xmm0
        vsubsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        vmovsd  %xmm0, (%r8)
        addq    $8, %rdx
        addq    $8, %rsi
        addq    $8, %rdi
        addq    $8, %r8
        decq    %r9
        jnz     .Linit_tail_loop
.Linit_done:

        # ---- rr = dot(n, r, r) --------------------------------------
        movq    16(%rsp), %rax
        movq    %rax, %rcx
        movq    %rbx, %rdx
        leaq    .Ld1(%rip), %r11
        pushq   %r11
        jmp     .Ldot
.Ld1:
        vmovsd  %xmm0, 40(%rsp)         # rr

        # ---- main iteration ------------------------------------------
.Lit:
        testq   %r15, %r15
        jz      .Ldone
        decq    %r15

        # apply(p, q)
        movq    24(%rsp), %rax          # u = p
        movq    32(%rsp), %rcx          # v = q
        leaq    .La2(%rip), %r11
        pushq   %r11
        jmp     .Lapply
.La2:
        # alpha = rr / dot(n, p, q)
        movq    24(%rsp), %rax
        movq    32(%rsp), %rcx
        movq    %rbx, %rdx
        leaq    .Ld2(%rip), %r11
        pushq   %r11
        jmp     .Ldot
.Ld2:
        vmovsd  40(%rsp), %xmm1         # rr
        vdivsd  %xmm0, %xmm1, %xmm3     # alpha = rr / dot

        # x[i] += alpha*p[i];  r[i] -= alpha*q[i]
        vbroadcastsd %xmm3, %ymm8
        movq    8(%rsp), %rax           # x
        movq    24(%rsp), %rcx          # p
        movq    16(%rsp), %rdx          # r
        movq    32(%rsp), %rsi          # q
        movq    %rbx, %rdi
        cmpq    $4, %rdi
        jb      .Lupd_tail
.Lupd_vec:
        vmovupd (%rcx), %ymm4
        vmulpd  %ymm8, %ymm4, %ymm4     # alpha*p
        vmovupd (%rax), %ymm5
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%rax)           # x += alpha*p
        vmovupd (%rsi), %ymm6
        vmulpd  %ymm8, %ymm6, %ymm6     # alpha*q
        vmovupd (%rdx), %ymm7
        vsubpd  %ymm6, %ymm7, %ymm7
        vmovupd %ymm7, (%rdx)           # r -= alpha*q
        addq    $32, %rax
        addq    $32, %rcx
        addq    $32, %rdx
        addq    $32, %rsi
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lupd_vec
.Lupd_tail:
        testq   %rdi, %rdi
        jz      .Lupd_done
.Lupd_tail_loop:
        vmovsd  (%rcx), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vmovsd  (%rax), %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%rax)
        vmovsd  (%rsi), %xmm6
        vmulsd  %xmm3, %xmm6, %xmm6
        vmovsd  (%rdx), %xmm7
        vsubsd  %xmm6, %xmm7, %xmm7
        vmovsd  %xmm7, (%rdx)
        addq    $8, %rax
        addq    $8, %rcx
        addq    $8, %rdx
        addq    $8, %rsi
        decq    %rdi
        jnz     .Lupd_tail_loop
.Lupd_done:

        # rr_new = dot(n, r, r);  beta = rr_new / rr
        movq    16(%rsp), %rax
        movq    %rax, %rcx
        movq    %rbx, %rdx
        leaq    .Ld3(%rip), %r11
        pushq   %r11
        jmp     .Ldot
.Ld3:
        vmovsd  40(%rsp), %xmm1         # old rr
        vmovsd  %xmm0, 40(%rsp)         # rr = rr_new
        vdivsd  %xmm1, %xmm0, %xmm2     # beta = rr_new / rr

        # p[i] = r[i] + beta*p[i]
        vbroadcastsd %xmm2, %ymm8
        movq    16(%rsp), %rdx          # r
        movq    24(%rsp), %rcx          # p
        movq    %rbx, %rdi
        cmpq    $4, %rdi
        jb      .Lp_tail
.Lp_vec:
        vmovupd (%rdx), %ymm4
        vmovupd (%rcx), %ymm5
        vmulpd  %ymm8, %ymm5, %ymm5     # beta*p
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%rcx)
        addq    $32, %rdx
        addq    $32, %rcx
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lp_vec
.Lp_tail:
        testq   %rdi, %rdi
        jz      .Lp_done
.Lp_tail_loop:
        vmovsd  (%rdx), %xmm4
        vmovsd  (%rcx), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%rcx)
        addq    $8, %rdx
        addq    $8, %rcx
        decq    %rdi
        jnz     .Lp_tail_loop
.Lp_done:
        jmp     .Lit

.Ldone:
        vmovsd  40(%rsp), %xmm0         # return rr
        vzeroupper
        addq    $56, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret


# ---------------------------------------------------------------------------
# apply(nx=r12, ny=r13, nz=r14, u=rax, v=rcx) -> writes v[]
# entered with a return address pushed on the stack (returns with ret).
# Clobbers: rdx,rsi,rdi,r8,r9,r10,r11, xmm0..xmm4, xmm8..xmm11
# ---------------------------------------------------------------------------
        .p2align 5
.Lapply:
        movq    $1, %r9                 # i1 = i+1
.Li:
        cmpq    %r12, %r9
        ja      .Lapply_done

        # i-direction offsets (byte offsets added to the current pointer)
        vpxor   %xmm8, %xmm8, %xmm8     # mask for (i-1)
        vpxor   %xmm9, %xmm9, %xmm9     # mask for (i+1)
        xorq    %rdx, %rdx
        xorq    %rsi, %rsi
        cmpq    $1, %r9
        jbe     .Lno_im                 # i == 0 : no i-1 neighbour
        movq    %r13, %rdx
        imulq   %r14, %rdx
        shlq    $3, %rdx                # 8*ny*nz
        negq    %rdx
        vpcmpeqd %xmm8, %xmm8, %xmm8
.Lno_im:
        cmpq    %r12, %r9
        jae     .Lno_ip                 # i == nx-1 : no i+1 neighbour
        movq    %r13, %rsi
        imulq   %r14, %rsi
        shlq    $3, %rsi
        vpcmpeqd %xmm9, %xmm9, %xmm9
.Lno_ip:

        movq    $1, %r10                # j1 = j+1
.Lj:
        cmpq    %r13, %r10
        ja      .Lnext_i

        # j-direction offsets
        vpxor   %xmm10, %xmm10, %xmm10  # mask for (j-1)
        vpxor   %xmm11, %xmm11, %xmm11  # mask for (j+1)
        xorq    %rdi, %rdi
        xorq    %r8, %r8
        cmpq    $1, %r10
        jbe     .Lno_jm                 # j == 0
        leaq    0(,%r14,8), %rdi        # 8*nz
        negq    %rdi
        vpcmpeqd %xmm10, %xmm10, %xmm10
.Lno_jm:
        cmpq    %r13, %r10
        jae     .Lno_jp                 # j == ny-1
        leaq    0(,%r14,8), %r8
        vpcmpeqd %xmm11, %xmm11, %xmm11
.Lno_jp:

        movq    $1, %r11                # k1 = k+1
.Lk:
        vmovsd  (%rax), %xmm0
        vmulsd  .LC6(%rip), %xmm0, %xmm0        # 6*u[c]
        vmovsd  (%rax,%rdx), %xmm1
        vandpd  %xmm8, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rax,%rsi), %xmm2
        vandpd  %xmm9, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm0, %xmm0
        vmovsd  (%rax,%rdi), %xmm3
        vandpd  %xmm10, %xmm3, %xmm3
        vsubsd  %xmm3, %xmm0, %xmm0
        vmovsd  (%rax,%r8), %xmm4
        vandpd  %xmm11, %xmm4, %xmm4
        vsubsd  %xmm4, %xmm0, %xmm0
        cmpq    $1, %r11
        je      .Lskip_km               # k == 0
        vsubsd  -8(%rax), %xmm0, %xmm0
.Lskip_km:
        cmpq    %r14, %r11
        je      .Lskip_kp               # k == nz-1
        vsubsd  8(%rax), %xmm0, %xmm0
.Lskip_kp:
        vmovsd  %xmm0, (%rcx)
        addq    $8, %rax
        addq    $8, %rcx
        incq    %r11
        cmpq    %r14, %r11
        jbe     .Lk

        incq    %r10
        jmp     .Lj
.Lnext_i:
        incq    %r9
        jmp     .Li
.Lapply_done:
        ret


# ---------------------------------------------------------------------------
# dot(n=%rdx, a=%rax, b=%rcx) -> sum in %xmm0
# entered with a return address pushed on the stack (returns with ret).
# Clobbers: rax, rcx, rdx, ymm0..ymm2
# ---------------------------------------------------------------------------
        .p2align 5
.Ldot:
        vpxor   %ymm0, %ymm0, %ymm0
        cmpq    $4, %rdx
        jb      .Ldot_tail_init
.Ldot_vec:
        vmovupd (%rax), %ymm1
        vmulpd  (%rcx), %ymm1, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rax
        addq    $32, %rcx
        subq    $4, %rdx
        cmpq    $4, %rdx
        jae     .Ldot_vec

        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
.Ldot_tail_init:
        testq   %rdx, %rdx
        jz      .Ldot_done
.Ldot_tail:
        vmovsd  (%rax), %xmm1
        vmulsd  (%rcx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rax
        addq    $8, %rcx
        decq    %rdx
        jnz     .Ldot_tail
.Ldot_done:
        ret


        .section .rodata
        .p2align 5
.LC6:
        .double 6.0

        .section .note.GNU-stack,"",@progbits
