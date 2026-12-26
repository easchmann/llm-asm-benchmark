#  void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#           double *tmp, const double *A, const double *B, const double *C, double *D)
#
#  tmp = alpha * A * B            (A: ni x nk, B: nk x nj, tmp: ni x nj)
#  D   = beta  * D + tmp * C      (C: nj x nl, D: ni x nl)
#
#  All matrices are row-major.  No borrowing of other routines, AVX (and below) only.
#
#  Register map
#    r15 = ni   rbp = nj   rbx = nk   r12 = nl
#    r8  = tmp  r9  = A    r10 = B / C base      r11,r13,r14,rax,rcx,rdx,rsi,rdi = scratch
#    ymm15 = alpha broadcast        ymm14 = beta broadcast
#
#  Stack arguments (after 6 pushes):  56(%rsp)=B  64(%rsp)=C  72(%rsp)=D

        .text
        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # ---- integer arguments -------------------------------------------------
        movq    %rdi, %r15              # ni
        movq    %rsi, %rbp              # nj
        movq    %rdx, %rbx              # nk
        movq    %rcx, %r12              # nl

        # ---- scalar arguments -------------------------------------------------
        vbroadcastsd %xmm0, %ymm15      # alpha
        vbroadcastsd %xmm1, %ymm14      # beta

        # ---- setup for phase 1 -----------------------------------------------
        movq    56(%rsp), %r10          # B base
        movq    %r8, %r13               # tmp row pointer (walks with i)
        movq    %r9, %r14               # A element pointer (walks with i, k)
        movq    %r15, %rdi              # i counter

        .p2align 4
# ==================== phase 1:  tmp = alpha * A * B ==========================
.Li1:
        testq   %rdi, %rdi
        jz      .Lp1_done

        # ---- zero the whole row tmp[i][*] ------------------------------------
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %r13, %rax
        movq    %rbp, %rsi
.Lz1a:
        cmpq    $8, %rsi
        jb      .Lz1b
        vmovupd %ymm0, (%rax)
        vmovupd %ymm0, 32(%rax)
        addq    $64, %rax
        subq    $8, %rsi
        jmp     .Lz1a
.Lz1b:
        cmpq    $4, %rsi
        jb      .Lz1c
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        subq    $4, %rsi
        jmp     .Lz1b
.Lz1c:
        testq   %rsi, %rsi
        jz      .Lz1_done
        vmovsd  %xmm0, (%rax)
        decq    %rsi
        jz      .Lz1_done
        vmovsd  %xmm0, 8(%rax)
        decq    %rsi
        jz      .Lz1_done
        vmovsd  %xmm0, 16(%rax)
.Lz1_done:

        # ---- k loop ----------------------------------------------------------
        movq    %r10, %r11              # B row pointer
        movq    %rbx, %rdx              # k counter
.Lk1:
        testq   %rdx, %rdx
        jz      .Lk1_done

        # a = alpha * A[i][k], broadcast over 4 lanes
        vmovsd  (%r14), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vbroadcastsd %xmm0, %ymm0

        # ---- j loop:  tmp[i][j] += a * B[k][j] -------------------------------
        movq    %r13, %rax              # tmp walker
        movq    %r11, %rcx              # B walker
        movq    %rbp, %rsi              # j counter
.Lj1a:
        cmpq    $8, %rsi
        jb      .Lj1b
        vmovupd (%rax), %ymm1
        vmovupd (%rcx), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rax)
        vmovupd 32(%rax), %ymm3
        vmovupd 32(%rcx), %ymm4
        vmulpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, 32(%rax)
        addq    $64, %rax
        addq    $64, %rcx
        subq    $8, %rsi
        jmp     .Lj1a
.Lj1b:
        cmpq    $4, %rsi
        jb      .Lj1c
        vmovupd (%rax), %ymm1
        vmovupd (%rcx), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rax)
        addq    $32, %rax
        addq    $32, %rcx
        subq    $4, %rsi
        jmp     .Lj1b
.Lj1c:
        testq   %rsi, %rsi
        jz      .Lj1_done
.Lj1s:
        vmovsd  (%rax), %xmm1
        vmovsd  (%rcx), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%rax)
        addq    $8, %rax
        addq    $8, %rcx
        decq    %rsi
        jnz     .Lj1s
.Lj1_done:
        addq    $8, %r14                       # next A element
        leaq    (%r11,%rbp,8), %r11            # next B row
        decq    %rdx
        jmp     .Lk1
.Lk1_done:
        leaq    (%r13,%rbp,8), %r13            # next tmp row
        decq    %rdi
        jmp     .Li1

# ==================== phase 2:  D = beta * D + tmp * C =======================
.Lp1_done:
        movq    64(%rsp), %r10          # C base
        movq    72(%rsp), %r13          # D row pointer (walks with i)
        movq    %r8, %r9                # tmp row pointer (walks with i)
        movq    %r15, %rdi              # i counter

        .p2align 4
.Li2:
        testq   %rdi, %rdi
        jz      .Ldone

        # ---- D[i][*] *= beta -------------------------------------------------
        movq    %r13, %rax
        movq    %r12, %rcx
.Lb2a:
        cmpq    $4, %rcx
        jb      .Lb2b
        vmovupd (%rax), %ymm0
        vmulpd  %ymm14, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        subq    $4, %rcx
        jmp     .Lb2a
.Lb2b:
        testq   %rcx, %rcx
        jz      .Lb2_done
.Lb2s:
        vmovsd  (%rax), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        decq    %rcx
        jnz     .Lb2s
.Lb2_done:

        # ---- k loop ----------------------------------------------------------
        movq    %r10, %r14              # C row pointer
        movq    %r9, %r11               # tmp element pointer
        movq    %rbp, %rsi              # k counter (= nj)
.Lk2:
        testq   %rsi, %rsi
        jz      .Lk2_done

        vmovsd  (%r11), %xmm0           # t = tmp[i][k]  (scalar, same order as C source)
        vbroadcastsd %xmm0, %ymm0

        # ---- j loop:  D[i][j] += t * C[k][j] ---------------------------------
        movq    %r13, %rax              # D walker
        movq    %r14, %rdx              # C walker
        movq    %r12, %rcx              # j counter (= nl)
.Lj2a:
        cmpq    $4, %rcx
        jb      .Lj2b
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd (%rax), %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rax)
        addq    $32, %rax
        addq    $32, %rdx
        subq    $4, %rcx
        jmp     .Lj2a
.Lj2b:
        testq   %rcx, %rcx
        jz      .Lj2_done
.Lj2s:
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  (%rax), %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%rax)
        addq    $8, %rax
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lj2s
.Lj2_done:
        addq    $8, %r11                        # next tmp element
        leaq    (%r14,%r12,8), %r14             # next C row
        decq    %rsi
        jmp     .Lk2
.Lk2_done:
        leaq    (%r13,%r12,8), %r13             # next D row
        leaq    (%r9,%rbp,8), %r9               # next tmp row
        decq    %rdi
        jmp     .Li2

        # ---- epilogue --------------------------------------------------------
.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
