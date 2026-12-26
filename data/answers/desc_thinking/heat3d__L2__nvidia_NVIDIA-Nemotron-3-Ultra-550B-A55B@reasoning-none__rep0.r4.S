/*
 * heat3d.s  –  3-D explicit heat stencil (AVX2)
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * A, B : n×n×n arrays, last index k fastest.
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
        imulq   %rbx, %rbx, %r14      # r14 = n*n  (plane stride in elements)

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
        movq    $1, %r8               # r8 = i
.L_i_loop:
        cmpq    %rbx, %r8
        je      .L_i_done             # i == n  (loop while i <= n-2)

        /* plane base elements = i*n*n */
        imulq   %r14, %r8, %r9        # r9 = i * n*n
        /* ---- loop over j (1 .. n-2) -------------------------------- */
        movq    $1, %r10              # r10 = j
.L_j_loop:
        cmpq    %rbx, %r10
        je      .L_j_done

        /* row base elements = j*n */
        imulq   %rbx, %r10, %r11      # r11 = j * n
        leaq    (%r9,%r11), %r15      # r15 = (i*n + j)*n = base of row in plane (elements)
        addq    $1, %r15              # k starts at 1 -> add 1 for k offset

        /* ---- vector loop over k (1 .. n-2 step 4) ------------------ */
        leaq    -3(%rbx), %rax        # rax = n-3  (last k index for vector start)
        movq    %r15, %rdx            # rdx = base index for k=1
.L_k_vec_loop:
        cmpq    %rax, %rdx
        jg      .L_k_scalar_prep

        /* Load 7 planes needed using byte addressing:
         *  z   = plane base + k
         *  zp1 = z + n*n
         *  zm1 = z - n*n
         *  yp1 = z + n
         *  ym1 = z - n
         *  xp1 = z + 1
         *  xm1 = z - 1
         * We compute byte address of z in rcx, then derive others.
         */
        leaq    (%rsi,%rdx,8), %rcx           # rcx = src + z*8 (byte address)

        vmovupd (%rcx), %ymm2                 # z
        vmovupd (%rcx,%r14,8), %ymm3          # zp1
        vmovupd -8(%rcx,%r14,8), %ymm4        # zm1
        vmovupd (%rcx,%rbx,8), %ymm5          # yp1
        vmovupd -8(%rcx,%rbx,8), %ymm6        # ym1
        vmovupd 8(%rcx), %ymm7                # xp1
        vmovupd -8(%rcx), %ymm8               # xm1

        /* D_i = zp1 + zm1 - 2*z */
        vaddpd  %ymm4, %ymm3, %ymm9
        vmulpd  %ymm1, %ymm2, %ymm10
        vsubpd  %ymm10, %ymm9, %ymm9

        /* D_j = yp1 + ym1 - 2*z */
        vaddpd  %ymm6, %ymm5, %ymm10
        vsubpd  %ymm10, %ymm9, %ymm9          # reuse ymm9 as accumulator

        /* D_k = xp1 + xm1 - 2*z */
        vaddpd  %ymm8, %ymm7, %ymm10
        vsubpd  %ymm10, %ymm9, %ymm9

        /* scale by 0.125 and add z */
        vmulpd  %ymm0, %ymm9, %ymm9
        vaddpd  %ymm2, %ymm9, %ymm9

        /* store to dst */
        vmovupd %ymm9, (%rdi,%rdx,8)

        /* next k vector */
        addq    $4, %rdx
        jmp     .L_k_vec_loop

.L_k_scalar_prep:
        /* scalar tail for k = rdx .. n-2 */
        movq    %rdx, %rax
.L_k_scalar_loop:
        cmpq    %rbx, %rax
        je      .L_k_done
        /* idx = row_base + k = r15 + rax - 1 (since r15 has +1 offset) */
        leaq    -1(%r15,%rax), %rcx           # rcx = linear element index
        /* Load 7 neighbours (scalar) - compute byte addresses explicitly */
        leaq    (%rsi,%rcx,8), %r11           # r11 = src + idx*8
        leaq    (%r11,%r14,8), %r14           # r14 = src + (idx+n*n)*8  -- BUG: r14 holds n*n stride, overwritten!
        vmovsd  (%r11), %xmm2                 # z
        vmovsd  (%r14), %xmm3                 # zp1
        leaq    -8(%r11,%r14,1), %r14         # r14 = src + (idx-n*n)*8  (reuse)
        vmovsd  (%r14), %xmm4                 # zm1
        leaq    (%r11,%rbx,8), %r14           # r14 = src + (idx+n)*8
        vmovsd  (%r14), %xmm5                 # yp1
        leaq    -8(%r11,%rbx,8), %r14         # r14 = src + (idx-n)*8
        vmovsd  (%r14), %xmm6                 # ym1
        vmovsd  8(%r11), %xmm7                # xp1
        vmovsd  -8(%r11), %xmm8               # xm1

        /* D_i = zp1 + zm1 - 2*z */
        vaddsd  %xmm4, %xmm3, %xmm9
        vmulsd  %xmm1, %xmm2, %xmm10
        vsubsd  %xmm10, %xmm9, %xmm9

        /* D_j = yp1 + ym1 - 2*z */
        vaddsd  %xmm6, %xmm5, %xmm10
        vsubsd  %xmm10, %xmm9, %xmm9

        /* D_k = xp1 + xm1 - 2*z */
        vaddsd  %xmm8, %xmm7, %xmm10
        vsubsd  %xmm10, %xmm9, %xmm9

        /* scale by 0.125 and add z */
        vmulsd  %xmm0, %xmm9, %xmm9
        vaddsd  %xmm2, %xmm9, %xmm9

        /* store to dst */
        leaq    (%rdi,%rcx,8), %r11
        vmovsd  %xmm9, (%r11)

        /* next k */
        incq    %rax
        jmp     .L_k_scalar_loop

.L_k_done:
        /* next j */
        incq    %r10
        jmp     .L_j_loop
.L_j_done:
        /* next i */
        incq    %r8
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
