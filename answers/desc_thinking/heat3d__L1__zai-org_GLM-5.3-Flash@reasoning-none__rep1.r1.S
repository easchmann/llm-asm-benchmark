/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * timesteps:
 *   B[i][j][k] = A[c] + 0.125*(A[i+1]-2A[c]+A[i-1])
 *                     + 0.125*(A[j+1]-2A[c]+A[j-1])
 *                     + 0.125*(A[k+1]-2A[c]+A[k-1]);
 *   A[...] = same with A/B swapped;
 * interior points only (1 <= i,j,k <= n-2); boundaries of both arrays stay put.
 *
 * Fix vs. previous version: %rbp is used as a row-base register and is
 * callee-saved, so it is now pushed/popped in the prologue/epilogue.
 *
 * Design:
 *  - One "half step" computes dst = stencil(src); each timestep runs it twice
 *    with (A,B) swapped (no calls; pure jumps within one function).
 *  - Vectorized along k (contiguous, last index): 4 doubles per ymm with
 *    vmovupd loads; k-1 / k+1 neighbours via -8/+8 displacements.
 *  - Arithmetic reproduces the naive C evaluation order bit exactly:
 *        2*A is exact, t_a = (nb1 - 2A) + nb2, s = (t_i + t_j) + t_k,
 *        result = s*0.125 + A   (*0.125 is an exact power-of-two scaling,
 *    so mul+add == fma(0.125, s, A) here).  Only plain AVX is required.
 *  - k tail (m = n-2 not a multiple of 4) done in scalar; full-vector tail
 *    loads stay inside the n^3-element array, stores are per vector landing
 *    only on interior k's, so no boundary element is ever overwritten.
 *
 * Register plan:
 *   r10/r11 = src/dst of current half step -> later sp/dp plane cursors
 *   r12=m=n-2, r13=8n row pitch, r14=8n^2 plane pitch, r15=-P, rbx=tsteps
 *   rcx,rdx,rdi,rbp,r8,r9 = row bases (c, dst, jm, jp, i+1, i-1)
 *   rax = byte index of k (8*k), rsi = k-loop counter
 * Stackframe: full, tail, saved src/dst, plane row-end, half-end, phase.
 */
        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $72, %rsp               # keep %rsp 16-byte aligned in the body

        movq    %rdx, %r10              # r10 = A (source of very first half step)
        movq    %rcx, %r11              # r11 = B (destination of very first half step)
        movq    %rdi, %rbx              # rbx = tsteps remaining
        movq    $0, 48(%rsp)            # phase flag: 0 = next half is the first of a timestep

        leaq    -2(%rsi), %r12          # r12 = m = n - 2  (interior count per axis)
        movq    %r12, %rax
        shrq    $2, %rax
        movq    %rax, (%rsp)            # full = m / 4    (vector groups per row)
        movq    %r12, %rax
        andq    $3, %rax
        movq    %rax, 8(%rsp)           # tail = m % 4    (scalar k's per row)

        leaq    (,%rsi,8), %r13         # r13 = R = 8n     (row pitch, bytes: j stride)
        movq    %rsi, %rax
        imulq   %r13, %rax
        movq    %rax, %r14              # r14 = P = 8n^2   (plane pitch, bytes: i stride)
        negq    %rax
        movq    %rax, %r15              # r15 = -P

        testq   %rbx, %rbx
        jz      .Ldone

        vbroadcastsd .Le125(%rip), %ymm0    # ymm0/xmm0 low = 0.125

.Ldo_half:                              # computes: dst(r11) = stencil(src(r10))
        movq    %r10, 16(%rsp)          # remember this half's src/dst
        movq    %r11, 24(%rsp)
        movq    %r12, %rax
        incq    %rax
        imulq   %r14, %rax
        addq    %r10, %rax
        movq    %rax, 40(%rsp)          # plane-cursor end: src + (n-1)*P
        leaq    (%r10, %r14), %r10      # r10 = sp = &src[1][0][0]
        leaq    (%r11, %r14), %r11      # r11 = dp = &dst[1][0][0]

.Lplane:
        leaq    (%r10, %r13), %rcx      # rcx = center row base &src[i][1][0]
        movq    %r10, %rdi              # rdi = jm row base          &src[i][j-1][0]
        leaq    (%r10, %r13, 2), %rbp   # rbp = jp row base          &src[i][j+1][0]
        leaq    (%r11, %r13), %rdx      # rdx = dst row base         &dst[i][1][0]
        leaq    (%rcx, %r14), %r8       # r8  = ip row base          &src[i+1][j][0]
        leaq    (%rcx, %r15), %r9       # r9  = im row base          &src[i-1][j][0]
        movq    %r12, %rax
        incq    %rax
        imulq   %r13, %rax
        addq    %r10, %rax
        movq    %rax, 32(%rsp)          # row-cursor end for this plane: sp + (n-1)*R

.Ljrow:
        movq    $8, %rax                # rax = 8*k, start at k = 1
        movq    (%rsp), %rsi            # vector group count
        testq   %rsi, %rsi
        jz      .Ltailpart
.Lvloop:
        vmovupd (%rdi, %rax), %ymm4     # jm
        vmovupd (%rbp, %rax), %ymm5     # jp
        vmovupd (%r8,  %rax), %ymm6     # ip
        vmovupd (%r9,  %rax), %ymm7     # im
        vmovupd (%rcx, %rax), %ymm1     # c (center)
        vmovupd -8(%rcx, %rax), %ymm2   # km
        vmovupd 8(%rcx, %rax), %ymm3    # kp
        vaddpd  %ymm1, %ymm1, %ymm8     # 2c   (exact)
        vsubpd  %ymm8, %ymm6, %ymm9     # ip - 2c
        vaddpd  %ymm7, %ymm9, %ymm9     # t1 = ip - 2c + im
        vsubpd  %ymm8, %ymm5, %ymm10    # jp - 2c
        vaddpd  %ymm4, %ymm10, %ymm10   # t2 = jp - 2c + jm
        vsubpd  %ymm8, %ymm3, %ymm11    # kp - 2c
        vaddpd  %ymm2, %ymm11, %ymm11   # t3 = kp - 2c + km
        vaddpd  %ymm10, %ymm9, %ymm12   # t1 + t2
        vaddpd  %ymm11, %ymm12, %ymm12  # s = (t1 + t2) + t3
        vmulpd  %ymm0, %ymm12, %ymm12   # * 0.125  (exact scaling)
        vaddpd  %ymm1, %ymm12, %ymm12   # + c
        vmovupd %ymm12, (%rdx, %rax)    # store dst[i][j][k..k+3]
        addq    $32, %rax
        decq    %rsi
        jnz     .Lvloop

.Ltailpart:
        movq    8(%rsp), %rsi           # remaining scalar k's (0..3)
        testq   %rsi, %rsi
        jz      .Lrowend
.Ltloop:
        vmovsd  (%rdi, %rax), %xmm4
        vmovsd  (%rbp, %rax), %xmm5
        vmovsd  (%r8,  %rax), %xmm6
        vmovsd  (%r9,  %rax), %xmm7
        vmovsd  (%rcx, %rax), %xmm1
        vmovsd  -8(%rcx, %rax), %xmm2
        vmovsd  8(%rcx, %rax), %xmm3
        vaddsd  %xmm1, %xmm1, %xmm8
        vsubsd  %xmm8, %xmm6, %xmm9
        vaddsd  %xmm7, %xmm9, %xmm9
        vsubsd  %xmm8, %xmm5, %xmm10
        vaddsd  %xmm4, %xmm10, %xmm10
        vsubsd  %xmm8, %xmm3, %xmm11
        vaddsd  %xmm2, %xmm11, %xmm11
        vaddsd  %xmm10, %xmm9, %xmm12
        vaddsd  %xmm11, %xmm12, %xmm12
        vmulsd  %xmm0, %xmm12, %xmm12
        vaddsd  %xmm1, %xmm12, %xmm12
        vmovsd  %xmm12, (%rdx, %rax)
        addq    $8, %rax
        decq    %rsi
        jnz     .Ltloop

.Lrowend:
        addq    %r13, %rcx              # advance all row cursors by one row
        addq    %r13, %rdx
        addq    %r13, %rdi
        addq    %r13, %rbp
        addq    %r13, %r8
        addq    %r13, %r9
        cmpq    32(%rsp), %rcx
        jne     .Ljrow

        addq    %r14, %r10              # next plane
        addq    %r14, %r11
        cmpq    40(%rsp), %r10
        jb      .Lplane

        movq    24(%rsp), %r10          # next half: src = this half's dst
        movq    16(%rsp), %r11          #            dst = this half's src
        cmpq    $0, 48(%rsp)
        je      .Lfirst_done
        movq    $0, 48(%rsp)            # second half finished -> timestep complete
        decq    %rbx
        jz      .Ldone
        jmp     .Ldo_half
.Lfirst_done:
        movq    $1, 48(%rsp)            # first half finished -> run the swap half
        jmp     .Ldo_half

.Ldone:
        addq    $72, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align  8
.Le125:
        .double 0.125
