        .section .rodata
        .p2align 3
.LC_six:
        .double 6.0

        .text

        /* rdi = destination, rsi = source, rcx = element count.
           destination[i] -= source[i].  Clobbers rax, rdx, ymm0, ymm1. */
        .macro SUB_RANGE
        movq    %rcx, %rax
        andq    $-4, %rax
        xorl    %edx, %edx
.Lsub_vec\@:
        cmpq    %rax, %rdx
        jae     .Lsub_tail\@
        vmovupd (%rsi,%rdx,8), %ymm0
        vmovupd (%rdi,%rdx,8), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rdx,8)
        addq    $4, %rdx
        jmp     .Lsub_vec\@
.Lsub_tail\@:
        cmpq    %rcx, %rdx
        jae     .Lsub_done\@
        vmovsd  (%rsi,%rdx,8), %xmm0
        vmovsd  (%rdi,%rdx,8), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rdx,8)
        incq    %rdx
        jmp     .Lsub_tail\@
.Lsub_done\@:
        .endm

        .equ L_NX,     -8
        .equ L_NY,     -16
        .equ L_NZ,     -24
        .equ L_ITERS,  -32
        .equ L_B,      -40
        .equ L_X,      -48
        .equ L_R,      -56
        .equ L_P,      -64
        .equ L_Q,      -72
        .equ L_N,      -80
        .equ L_ROWS,   -88
        .equ L_PLANE,  -96
        .equ L_SRC,    -104
        .equ L_DST,    -112
        .equ L_PHASE,  -120
        .equ L_RHO,    -128
        .equ L_ALPHA,  -136
        .equ L_BETA,   -144

        .p2align 4
        .globl cg
        .type cg, @function
cg:
        pushq   %rbp
        movq    %rsp, %rbp
        subq    $192, %rsp

        movq    %rdi, L_NX(%rbp)
        movq    %rsi, L_NY(%rbp)
        movq    %rdx, L_NZ(%rbp)
        movq    %rcx, L_ITERS(%rbp)
        movq    %r8, L_B(%rbp)
        movq    %r9, L_X(%rbp)

        /* N = nx*ny*nz, ROWS = nx*ny, PLANE = ny*nz. */
        movq    %rdi, %rax
        imulq   %rsi, %rax
        movq    %rax, L_ROWS(%rbp)
        imulq   %rdx, %rax
        movq    %rax, L_N(%rbp)

        movq    %rsi, %r10
        imulq   %rdx, %r10
        movq    %r10, L_PLANE(%rbp)

        /* r = work, p = work+N, q = work+2*N. */
        movq    16(%rbp), %r11
        movq    %r11, L_R(%rbp)
        leaq    (%r11,%rax,8), %r10
        movq    %r10, L_P(%rbp)
        leaq    (%r10,%rax,8), %r10
        movq    %r10, L_Q(%rbp)

        /* First compute q = A*x. */
        movq    L_X(%rbp), %rax
        movq    %rax, L_SRC(%rbp)
        movq    L_Q(%rbp), %rax
        movq    %rax, L_DST(%rbp)
        movq    $0, L_PHASE(%rbp)
        jmp     .Lapply_A

.Lafter_initial_A:
        /* r = b-q, p = r, and rho = r^T r. */
        movq    L_B(%rbp), %r8
        movq    L_R(%rbp), %r9
        movq    L_P(%rbp), %r10
        movq    L_Q(%rbp), %r11
        movq    L_N(%rbp), %rcx
        movq    %rcx, %rax
        andq    $-4, %rax
        xorl    %edx, %edx
        vxorpd  %ymm0, %ymm0, %ymm0

.Linitial_vec:
        cmpq    %rax, %rdx
        jae     .Linitial_reduce
        vmovupd (%r8,%rdx,8), %ymm1
        vsubpd  (%r11,%rdx,8), %ymm1, %ymm1
        vmovupd %ymm1, (%r9,%rdx,8)
        vmovupd %ymm1, (%r10,%rdx,8)
        vmulpd  %ymm1, %ymm1, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %rdx
        jmp     .Linitial_vec

.Linitial_reduce:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

.Linitial_tail:
        cmpq    %rcx, %rdx
        jae     .Linitial_done
        vmovsd  (%r8,%rdx,8), %xmm1
        vsubsd  (%r11,%rdx,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r9,%rdx,8)
        vmovsd  %xmm1, (%r10,%rdx,8)
        vmulsd  %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        incq    %rdx
        jmp     .Linitial_tail

.Linitial_done:
        vmovsd  %xmm0, L_RHO(%rbp)
        cmpq    $0, L_ITERS(%rbp)
        je      .Lreturn

.Literation:
        /* q = A*p. */
        movq    L_P(%rbp), %rax
        movq    %rax, L_SRC(%rbp)
        movq    L_Q(%rbp), %rax
        movq    %rax, L_DST(%rbp)
        movq    $1, L_PHASE(%rbp)
        jmp     .Lapply_A

.Lafter_iteration_A:
        /* denom = p^T q. */
        movq    L_P(%rbp), %r8
        movq    L_Q(%rbp), %r9
        movq    L_N(%rbp), %rcx
        movq    %rcx, %rax
        andq    $-4, %rax
        xorl    %edx, %edx
        vxorpd  %ymm0, %ymm0, %ymm0

.Ldenom_vec:
        cmpq    %rax, %rdx
        jae     .Ldenom_reduce
        vmovupd (%r8,%rdx,8), %ymm1
        vmulpd  (%r9,%rdx,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rdx
        jmp     .Ldenom_vec

.Ldenom_reduce:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

.Ldenom_tail:
        cmpq    %rcx, %rdx
        jae     .Ldenom_done
        vmovsd  (%r8,%rdx,8), %xmm1
        vmulsd  (%r9,%rdx,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rdx
        jmp     .Ldenom_tail

.Ldenom_done:
        /* alpha = old_rho/denom. */
        vmovsd  L_RHO(%rbp), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, L_ALPHA(%rbp)
        vbroadcastsd L_ALPHA(%rbp), %ymm3

        /* x += alpha*p, r -= alpha*q, and form the new residual norm. */
        movq    L_X(%rbp), %r8
        movq    L_R(%rbp), %r9
        movq    L_P(%rbp), %r10
        movq    L_Q(%rbp), %r11
        movq    L_N(%rbp), %rcx
        movq    %rcx, %rax
        andq    $-4, %rax
        xorl    %edx, %edx
        vxorpd  %ymm0, %ymm0, %ymm0

.Lupdate_vec:
        cmpq    %rax, %rdx
        jae     .Lupdate_reduce

        vmovupd (%r10,%rdx,8), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  (%r8,%rdx,8), %ymm1, %ymm1
        vmovupd %ymm1, (%r8,%rdx,8)

        vmovupd (%r11,%rdx,8), %ymm2
        vmulpd  %ymm3, %ymm2, %ymm2
        vmovupd (%r9,%rdx,8), %ymm1
        vsubpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%r9,%rdx,8)

        vmulpd  %ymm1, %ymm1, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %rdx
        jmp     .Lupdate_vec

.Lupdate_reduce:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

.Lupdate_tail:
        cmpq    %rcx, %rdx
        jae     .Lupdate_done

        vmovsd  (%r10,%rdx,8), %xmm1
        vmulsd  %xmm3, %xmm1, %xmm1
        vaddsd  (%r8,%rdx,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r8,%rdx,8)

        vmovsd  (%r11,%rdx,8), %xmm2
        vmulsd  %xmm3, %xmm2, %xmm2
        vmovsd  (%r9,%rdx,8), %xmm1
        vsubsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%r9,%rdx,8)

        vmulsd  %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        incq    %rdx
        jmp     .Lupdate_tail

.Lupdate_done:
        /* beta = new_rho/old_rho; save new_rho for the next iteration. */
        vmovsd  L_RHO(%rbp), %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2
        vmovsd  %xmm2, L_BETA(%rbp)
        vmovsd  %xmm0, L_RHO(%rbp)
        vbroadcastsd L_BETA(%rbp), %ymm3

        /* p = r + beta*p. */
        movq    L_P(%rbp), %r8
        movq    L_R(%rbp), %r9
        movq    L_N(%rbp), %rcx
        movq    %rcx, %rax
        andq    $-4, %rax
        xorl    %edx, %edx

.Lp_vec:
        cmpq    %rax, %rdx
        jae     .Lp_tail
        vmovupd (%r8,%rdx,8), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  (%r9,%rdx,8), %ymm1, %ymm1
        vmovupd %ymm1, (%r8,%rdx,8)
        addq    $4, %rdx
        jmp     .Lp_vec

.Lp_tail:
        cmpq    %rcx, %rdx
        jae     .Lp_done
        vmovsd  (%r8,%rdx,8), %xmm1
        vmulsd  %xmm3, %xmm1, %xmm1
        vaddsd  (%r9,%rdx,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r8,%rdx,8)
        incq    %rdx
        jmp     .Lp_tail

.Lp_done:
        subq    $1, L_ITERS(%rbp)
        jnz     .Literation
        jmp     .Lreturn

        /* Compute dst = A*src.  The neighbor passes are ordered i, j, k;
           within each pass the lower neighbor is subtracted before the
           upper neighbor. */
.Lapply_A:
        movq    L_SRC(%rbp), %rsi
        movq    L_DST(%rbp), %rdi
        movq    L_N(%rbp), %rcx
        movq    %rcx, %rax
        andq    $-4, %rax
        xorl    %edx, %edx
        vbroadcastsd .LC_six(%rip), %ymm6

.Linit6_vec:
        cmpq    %rax, %rdx
        jae     .Linit6_tail
        vmovupd (%rsi,%rdx,8), %ymm0
        vmulpd  %ymm6, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rdx,8)
        addq    $4, %rdx
        jmp     .Linit6_vec

.Linit6_tail:
        cmpq    %rcx, %rdx
        jae     .Linit6_done
        vmovsd  (%rsi,%rdx,8), %xmm0
        vmulsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rdx,8)
        incq    %rdx
        jmp     .Linit6_tail

.Linit6_done:
        /* Neighbors in the i direction; each plane has PLANE elements. */
        movq    L_NX(%rbp), %rax
        cmpq    $1, %rax
        jle     .Lskip_i
        decq    %rax
        movq    %rax, %r10
        movq    L_SRC(%rbp), %r8
        movq    L_DST(%rbp), %r9

.Li_pairs:
        movq    L_PLANE(%rbp), %rcx
        movq    L_PLANE(%rbp), %rax
        leaq    (%r9,%rax,8), %rdi
        movq    %r8, %rsi
        SUB_RANGE

        movq    L_PLANE(%rbp), %rcx
        movq    %r9, %rdi
        movq    L_PLANE(%rbp), %rax
        leaq    (%r8,%rax,8), %rsi
        SUB_RANGE

        movq    L_PLANE(%rbp), %rax
        leaq    (%r8,%rax,8), %r8
        leaq    (%r9,%rax,8), %r9
        decq    %r10
        jnz     .Li_pairs

.Lskip_i:
        /* Neighbors in the j direction; each row has nz elements. */
        movq    L_NY(%rbp), %rax
        cmpq    $1, %rax
        jle     .Lskip_j
        movq    L_NX(%rbp), %r11
        movq    L_SRC(%rbp), %r8
        movq    L_DST(%rbp), %r9

.Lj_planes:
        movq    L_NY(%rbp), %r10
        decq    %r10

.Lj_pairs:
        movq    L_NZ(%rbp), %rcx
        movq    L_NZ(%rbp), %rax
        leaq    (%r9,%rax,8), %rdi
        movq    %r8, %rsi
        SUB_RANGE

        movq    L_NZ(%rbp), %rcx
        movq    %r9, %rdi
        movq    L_NZ(%rbp), %rax
        leaq    (%r8,%rax,8), %rsi
        SUB_RANGE

        movq    L_NZ(%rbp), %rax
        leaq    (%r8,%rax,8), %r8
        leaq    (%r9,%rax,8), %r9
        decq    %r10
        jnz     .Lj_pairs

        /* Advance from the last row of this plane to the next plane. */
        movq    L_NZ(%rbp), %rax
        leaq    (%r8,%rax,8), %r8
        leaq    (%r9,%rax,8), %r9
        decq    %r11
        jnz     .Lj_planes

.Lskip_j:
        /* Neighbors in the contiguous k direction. */
        movq    L_NZ(%rbp), %rax
        cmpq    $1, %rax
        jle     .Lapply_done
        movq    L_ROWS(%rbp), %r10
        movq    L_SRC(%rbp), %r8
        movq    L_DST(%rbp), %r9

.Lk_rows:
        movq    L_NZ(%rbp), %rcx
        decq    %rcx

        /* dst[k+1] -= src[k], k = 0 .. nz-2. */
        leaq    8(%r9), %rdi
        movq    %r8, %rsi
        SUB_RANGE

        /* dst[k] -= src[k+1], k = 0 .. nz-2. */
        movq    %r9, %rdi
        leaq    8(%r8), %rsi
        SUB_RANGE

        movq    L_NZ(%rbp), %rax
        leaq    (%r8,%rax,8), %r8
        leaq    (%r9,%rax,8), %r9
        decq    %r10
        jnz     .Lk_rows

.Lapply_done:
        cmpq    $0, L_PHASE(%rbp)
        je      .Lafter_initial_A
        jmp     .Lafter_iteration_A

.Lreturn:
        vmovsd  L_RHO(%rbp), %xmm0
        vzeroupper
        leave
        ret

        .size cg, .-cg
        .section .note.GNU-stack,"",@progbits
