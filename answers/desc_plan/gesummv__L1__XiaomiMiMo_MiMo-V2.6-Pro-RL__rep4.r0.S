# gesummv: y[i] = alpha * (A[i]·x) + beta * (B[i]·x)
#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y);
#
# System V AMD64 ABI:
#   n    -> rdi
#   alpha-> xmm0   (preserved, never overwritten)
#   beta -> xmm1   (preserved, never overwritten)
#   A    -> rsi
#   B    -> rdx
#   tmp  -> rcx
#   x    -> r8
#   y    -> r9
#
# A and B are n x n, row major (element (i,j) at index i*n + j).

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx
        shlq    $3, %rbx                 # rbx = 8*n  (row byte length / stride)
        movq    %rbx, %r15
        andq    $-32, %r15               # r15 = 32*floor(n/4)  (vector bound)

        movq    %rsi, %r10               # r10 = running ptr to A[i][0]
        movq    %rdx, %r11               # r11 = running ptr to B[i][0]
        movq    %rcx, %r12               # r12 = running ptr to &tmp[i]
        movq    %r9,  %r13               # r13 = running ptr to &y[i]
        movq    %rdi, %r14               # r14 = row counter (n >= 1)
        # r8 = &x[0] (constant)

.Lrow_loop:
        xorq    %rax, %rax               # rax = byte offset j*8 within row
        vxorpd  %ymm5, %ymm5, %ymm5      # 4-lane accumulator for A* x
        vxorpd  %ymm6, %ymm6, %ymm6      # 4-lane accumulator for B* x
        vxorpd  %xmm7, %xmm7, %xmm7      # scalar tail accumulator for A* x
        vxorpd  %xmm8, %xmm8, %xmm8      # scalar tail accumulator for B* x

        # ---- main vector loop: j = 0,4,8,... while j + 4 <= n -------
        testq   %r15, %r15
        jz      .Ltail_start
.Lvec_loop:
        vmovupd (%r10,%rax), %ymm2       # A[i][j..j+3]
        vmovupd (%r11,%rax), %ymm3       # B[i][j..j+3]
        vmovupd (%r8,%rax),  %ymm4       # x[j..j+3]
        vmulpd  %ymm4, %ymm2, %ymm2      # A chunk * x chunk
        vmulpd  %ymm4, %ymm3, %ymm3      # B chunk * x chunk
        vaddpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm3, %ymm6, %ymm6
        addq    $32, %rax
        cmpq    %r15, %rax
        jb      .Lvec_loop

        # ---- scalar tail: j = 4*floor(n/4) .. n-1 (0..3 of them) ----
.Ltail_start:
        cmpq    %rbx, %rax
        jae     .Lreduce
.Ltail_loop:
        vmovsd  (%r10,%rax), %xmm2        # A[i][j]
        vmulsd  (%r8,%rax),  %xmm2, %xmm2 # A[i][j] * x[j]
        vaddsd  %xmm7, %xmm2, %xmm7
        vmovsd  (%r11,%rax), %xmm2        # B[i][j]
        vmulsd  (%r8,%rax),  %xmm2, %xmm2 # B[i][j] * x[j]
        vaddsd  %xmm8, %xmm2, %xmm8
        addq    $8, %rax
        cmpq    %rbx, %rax
        jb      .Ltail_loop

        # ---- horizontal reduction and final combination -------------
.Lreduce:
        # sumA = hsum(ymm5) + tailA
        vextractf128 $1, %ymm5, %xmm2    # xmm2 = (p2, p3)
        vaddpd  %xmm2, %xmm5, %xmm2      # (p0+p2, p1+p3)
        vunpckhpd %xmm2, %xmm2, %xmm3    # (p1+p3, p1+p3)
        vaddsd  %xmm3, %xmm2, %xmm2      # p0+p2+p1+p3
        vaddsd  %xmm7, %xmm2, %xmm2      # xmm2 = sumA

        # sumB = hsum(ymm6) + tailB
        vextractf128 $1, %ymm6, %xmm3    # xmm3 = (q2, q3)
        vaddpd  %xmm3, %ymm6, %xmm3      # (q0+q2, q1+q3)   (xmm3 = ymm6 low half + xmm3)
        vunpckhpd %xmm3, %xmm3, %xmm4    # (q1+q3, q1+q3)
        vaddsd  %xmm4, %xmm3, %xmm3      # q0+q2+q1+q3
        vaddsd  %xmm8, %xmm3, %xmm3      # xmm3 = sumB

        vmovsd  %xmm2, (%r12)            # tmp[i] = sumA
        vmulsd  %xmm0, %xmm2, %xmm2      # alpha * tmp[i]
        vmulsd  %xmm1, %xmm3, %xmm3      # beta  * sumB
        vaddsd  %xmm3, %xmm2, %xmm2      # alpha*tmp[i] + beta*sumB
        vmovsd  %xmm2, (%r13)            # y[i]

        # ---- advance to next row ------------------------------------
        addq    %rbx, %r10               # next A row
        addq    %rbx, %r11               # next B row
        addq    $8, %r12                 # next tmp element
        addq    $8, %r13                 # next y element
        decq    %r14
        jnz     .Lrow_loop

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
