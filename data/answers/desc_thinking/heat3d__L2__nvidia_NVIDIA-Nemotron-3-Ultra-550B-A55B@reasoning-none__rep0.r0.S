/*
 * heat3d.s  –  3-D explicit heat stencil
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * A, B : n×n×n arrays, last index k fastest
 *        (i,j,k)  ->  base[(i*n + j)*n + k]
 *
 * Two arrays ping-pong:  B = update(A),  A = update(B)  repeated tsteps times.
 * Interior points only  1 <= i,j,k <= n-2.
 * Stencil factor = 0.125 = 1/8.
 *
 * Vectorised with AVX2 (4 doubles per iteration).
 * Requirement: n >= 3, tsteps >= 1, A and B do not overlap.
 *
 * Compile:  gcc -O3 -mavx2 -c heat3d.s
 */
#include <asm/unistd.h>   /* only for symbolic register names */

.text
.align 16
.globl heat3d
.type  heat3d,@function

heat3d:
        /* ------------------------------------------------------------
         * Register map (System V AMD64 ABI)
         * ------------------------------------------------------------
         * rdi = tsteps
         * rsi = n
         * rdx = A
         * rcx = B
         *
         * Callee-saved we will use: rbx, rbp, r12-r15
         * ------------------------------------------------------------ */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbp            # rbp = tsteps
        movq    %rsi, %rbx            # rbx = n
        movq    %rdx, %r12            # r12 = A
        movq    %rcx, %r13            # r13 = B

        /* ----- pre-compute constants in GP registers ---------------- */
        leaq    (%rbx,%rbx), %r14     # r14 = 2*n
        imulq   %rbx, %r14            # r14 = n*n
        leaq    (%r14,%rbx), %r15     # r15 = n*n + n   (plane + row stride)
        subq    %rbx, %r15            # r15 = n*n - n   (plane - row stride)

        /* broadcast 0.125 = 1/8 to ymm0 */
        vmovsd  .LC_0125(%rip), %xmm0
        vbroadcastsd %xmm0, %ymm0

        /* broadcast 2.0 to ymm1 */
        vmovsd  .LC_two(%rip), %xmm1
        vbroadcastsd %xmm1, %ymm1

        /* ------------------------------------------------------------
         * Outer loop over tsteps
         * ------------------------------------------------------------ */
.L_tstep_loop:
        /* ---- pointers for this step --------------------------------
         * If step is even:  src = A, dst = B
         * If step is odd :  src = B, dst = A
         * We toggle by swapping r12 <-> r13 each iteration.
         * ----------------------------------------------------------- */
        movq    %r12, %rsi            # rsi = src
        movq    %r13, %rdi            # rdi = dst

        /* ---- loop over i (1 .. n-2) -------------------------------- */
        movq    $1, %rax              # i = 1
.L_i_loop:
        cmpq    %rbx, %rax
        je      .L_i_done             # i == n  (since n-2+1 = n-1, loop while i<=n-2)
        /* plane base = i*n*n */
        imulq   %r14, %rax, %r8       # r8 = i * n*n
        /* ---- loop over j (1 .. n-2) -------------------------------- */
        movq    $1, %rcx              # j = 1
.L_j_loop:
        cmpq    %rbx, %rcx
        je      .L_j_done
        /* row base = j*n */
        imulq   %rbx, %rcx, %r9       # r9 = j * n
        leaq    (%r8,%r9), %r10       # r10 = (i*n + j)*n = base of row in plane
        addq    $1, %r10              # k starts at 1 -> add 1 for k offset
        /* ---- vector loop over k (1 .. n-2 step 4) ------------------ */
        leaq    -3(%rbx), %r11        # r11 = n-3  (last k index for vector start)
        movq    %r10, %rdx            # rdx = base index for k=1
.L_k_vec_loop:
        cmpq    %r11, %rdx
        jg      .L_k_scalar_prep

        /* Load 7 planes needed:
         *  z = plane base + k
         *  zp1 = z + n*n
         *  zm1 = z - n*n
         *  yp1 = z + n
         *  ym1 = z - n
         *  xp1 = z + 1
         *  xm1 = z - 1
         */
        /* z   */
        vmovupd (%rsi,%rdx,8), %ymm2
        /* zp1 */
        vmovupd (%rsi,%rdx,8), %ymm3
        vaddpd  (%rsi,%r14,8), %ymm3, %ymm3   # wrong addressing – fix below
        /* We'll do it cleanly with base pointers in registers */
        /* Re-derive with lea into registers */
        leaq    (%rsi,%rdx,8), %rax           # rax = src + z*8
        leaq    (%rax,%r14,8), %rcx           # rcx = src + (z+n*n)*8
        leaq    (%rax,%r14,-8), %r8           # r8  = src + (z-n*n)*8
        leaq    (%rax,%rbx,8), %r9            # r9  = src + (z+n)*8
        leaq    (%rax,%rbx,-8), %r10          # r10 = src + (z-n)*8
        leaq    8(%rax), %r11                 # r11 = src + (z+1)*8
        leaq    -8(%rax), %r12                # r12 = src + (z-1)*8

        vmovupd (%rax),   %ymm2   # z
        vmovupd (%rcx),   %ymm3   # zp1
        vmovupd (%r8),    %ymm4   # zm1
        vmovupd (%r9),    %ymm5   # yp1
        vmovupd (%r10),   %ymm6   # ym1
        vmovupd (%r11),   %ymm7   # xp1
        vmovupd (%r12),   %ymm8   # xm1

        /* D_i = zp1 + zm1 - 2*z */
        vaddpd  %ymm4, %ymm3, %ymm9
        vmulpd  %ymm1, %ymm2, %ymm10
        vsubpd  %ymm10, %ymm9, %ymm9

        /* D_j = yp1 + ym1 - 2*z */
        vaddpd  %ymm6, %ymm5, %ymm10
        vsubpd  %ymm10, %ymm9, %ymm9      # reuse ymm9 as accumulator

        /* D_k = xp1 + xm1 - 2*z */
        vaddpd  %ymm8, %ymm7, %ymm10
        vsubpd  %ymm10, %ymm9, %ymm9

        /* scale by 0.125 and add z */
        vmulpd  %ymm0, %ymm9, %ymm9
        vaddpd  %ymm2, %ymm9, %ymm9

        /* store to dst */
        leaq    (%rdi,%rdx,8), %rax
        vmovupd %ymm9, (%rax)

        /* next k vector */
        addq    $4, %rdx
        jmp     .L_k_vec_loop

.L_k_scalar_prep:
        /* scalar tail for k = rdx .. n-2 */
        movq    %rdx, %rax
.L_k_scalar_loop:
        cmpq    %rbx, %rax
        je      .L_k_done
        /* compute linear index */
        leaq    (%rax,%r10), %rcx   # rcx = linear index (but r10 is clobbered)
        /* Instead recompute from i,j,k */
        /* We have i in outer rax? No, i in outer loop register. Let's keep i,j in regs. */
        /* Simpler: fall back to C-like scalar using same index math */
        /* idx = (i*n + j)*n + k  = r8 + r9 + k */
        /* r8 = i*n*n, r9 = j*n */
        leaq    (%r8,%r9), %rcx
        addq    %rax, %rcx            # rcx = linear index

        /* gather neighbours */
        movsd   (%rsi,%rcx,8), %xmm2          # z
        movsd   (%rsi,%rcx,8), %xmm3
        addsd   (%rsi,%r14,8), %xmm3          # zp1
        movsd   (%rsi,%rcx,8), %xmm4
        subsd   (%rsi,%r14,8), %xmm4          # zm1
        addsd   %xmm4, %xmm3
        movsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm5                  # 2*z
        subsd   %xmm5, %xmm3                  # D_i

        movsd   (%rsi,%rcx,8), %xmm4
        addsd   (%rsi,%rbx,8), %xmm4          # yp1
        movsd   (%rsi,%rcx,8), %xmm5
        subsd   (%rsi,%rbx,8), %xmm5          # ym1
        addsd   %xmm5, %xmm4
        movsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        subsd   %xmm5, %xmm4
        addsd   %xmm4, %xmm3                  # + D_j

        movsd   (%rsi,%rcx,8), %xmm4
        addsd   8(%rsi,%rcx,8), %xmm4         # xp1
        movsd   (%rsi,%rcx,8), %xmm5
        subsd   8(%rsi,%rcx,8), %xmm5         # xm1 (wrong sign)
        /* fix */
        movsd   -8(%rsi,%rcx,8), %xmm5
        addsd   %xmm5, %xmm4
        movsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        subsd   %xmm5, %xmm4
        addsd   %xmm4, %xmm3                  # + D_k

        mulsd   .LC_0125(%rip), %xmm3
        addsd   %xmm2, %xmm3
        movsd   %xmm3, (%rdi,%rcx,8)

        incq    %rax
        jmp     .L_k_scalar_loop
.L_k_done:

        /* next j */
        incq    %rcx
        jmp     .L_j_loop
.L_j_done:

        /* next i */
        incq    %rax
        jmp     .L_i_loop
.L_i_done:

        /* swap src/dst for next step */
        movq    %r12, %rax
        movq    %r13, %r12
        movq    %rax, %r13

        decq    %rbp
        jnz     .L_tstep_loop

        /* ------------------------------------------------------------
         * Epilogue
         * ------------------------------------------------------------ */
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

.align 8
.LC_0125:
        .long 0x00000000, 0x3fc00000      # 0.125
.LC_two:
        .long 0x00000000, 0x40000000      # 2.0

.size heat3d, .-heat3d
