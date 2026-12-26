# jacobi2d(tsteps, n, A, B)  --  x86-64, System V, GNU as / AT&T
#
#   void jacobi2d(long tsteps, long n, double *A, double *B);
#
# A and B are n x n row-major; only interior points 1..n-2 (rows and cols)
# are written, the border is fixed.  Per time step two sequential sweeps:
#   D: B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
#   S: A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
# The two sweeps must not be fused (the second reads values just produced by
# the first), so the code is one sweep body run 2*tsteps times, swapping the
# source/destination pointers after every half step.
#
# No calls, no stack locals, no .rodata: the constant 0.2 is materialized from
# its bit pattern in registers at entry.

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # ---- guards (n >= 3, tsteps >= 1 promised, but be defensive) ----
        cmpq    $3, %rsi
        jl      .Ldone
        cmpq    $1, %rdi
        jl      .Ldone

        # ---- long lived values ---------------------------------------
        movq    %rsi, %r12              # n
        movq    %rsi, %rbx
        shlq    $3, %rbx                # S = 8*n  (byte stride of a row)
        movq    %rdx, %r13              # src  = A
        movq    %rcx, %r14              # dst  = B
        # rdi = remaining time steps

        # ---- constant 0.2 = 0x3FC999999999999A ----------------------
        movabsq $0x3FC999999999999A, %rax
        vmovq   %rax, %xmm5
        vbroadcastsd %xmm5, %ymm5       # 0.2 in all four lanes

        # ================= time step loop ============================
.Ltime:
        movl    $2, %r15d               # two half steps per time step

        # ============== one half step (one Jacobi sweep) =============
.Lhalf:
        movq    %r13, %rdx              # P_up  = src row i-1 (starts at row 0)
        leaq    (%r13,%rbx), %rcx       # P_mid = src row i   (row 1)
        leaq    (%r13,%rbx,2), %rsi     # P_dn  = src row i+1 (row 2)
        leaq    (%r14,%rbx), %r10       # Q     = dst row i   (row 1)
        leaq    -2(%r12), %r8           # n-2 interior rows (i = 1 .. n-2)

        # ---------------- row loop ----------------------------------
.Lrow:
        leaq    -2(%r12), %r9
        shrq    $2, %r9                 # num_vec = (n-2) >> 2
        movq    $8, %rax                # byte offset of first interior column

        testq   %r9, %r9
        je      .Ltail                  # no full 4-wide chunk (n-2 < 4)

        # ------------- vector loop: 4 columns per iteration ---------
        # column smoothing, order matches the C expression exactly:
        # center, left, right, up, down, then multiply by 0.2
.Lvec:
        vmovupd (%rcx,%rax), %ymm0              # [i][j .. j+3]
        vaddpd  -8(%rcx,%rax), %ymm0, %ymm0     # [i][j-1 .. j+2]  (left)
        vaddpd  8(%rcx,%rax), %ymm0, %ymm0      # [i][j+1 .. j+4]  (right)
        vaddpd  (%rdx,%rax), %ymm0, %ymm0       # [i-1][j .. j+3]  (up)
        vaddpd  (%rsi,%rax), %ymm0, %ymm0       # [i+1][j .. j+3]  (down)
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%r10,%rax)              # write dst interior only
        addq    $32, %rax
        decq    %r9
        jne     .Lvec

        # ------------- scalar tail: 0..3 leftover columns -----------
.Ltail:
        leaq    -2(%r12), %r11
        andq    $3, %r11                # tail = (n-2) & 3
        testq   %r11, %r11
        je      .Lnext

.Lscol:
        vmovsd  (%rcx,%rax), %xmm0
        vaddsd  -8(%rcx,%rax), %xmm0, %xmm0
        vaddsd  8(%rcx,%rax), %xmm0, %xmm0
        vaddsd  (%rdx,%rax), %xmm0, %xmm0
        vaddsd  (%rsi,%rax), %xmm0, %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10,%rax)
        addq    $8, %rax
        decq    %r11
        jne     .Lscol

        # ---------------- advance to next row -----------------------
.Lnext:
        addq    %rbx, %rdx
        addq    %rbx, %rcx
        addq    %rbx, %rsi
        addq    %rbx, %r10
        decq    %r8
        jne     .Lrow

        # ---- end of half step: source/destination roles swap --------
        xchgq   %r13, %r14
        decl    %r15d
        jne     .Lhalf

        decq    %rdi
        jne     .Ltime

        # ================= epilogue ==================================
.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .note.GNU-stack,"",@progbits
