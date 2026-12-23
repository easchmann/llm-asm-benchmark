        .text
        .globl  gemm
        .type   gemm, @function

gemm:
        # ---- save callee-saved registers ----
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # System V AMD64 arguments:
        #   %rdi = ni, %rsi = nj, %rdx = nk
        #   %rcx = C,  %r8  = A,  %r9  = B
        #   %xmm0 = alpha, %xmm1 = beta
        #
        # Constants kept alive over the whole function:
        #   %xmm15 : alpha (scalar)          %ymm10 : alpha x 4
        #   %xmm1  : beta  (scalar)          %ymm14 : beta  x 4
        vmovapd         %xmm0, %xmm15
        vmovddup        %xmm0, %xmm10
        vinsertf128     $1, %xmm10, %ymm10, %ymm10
        vmovddup        %xmm1, %xmm14
        vinsertf128     $1, %xmm14, %ymm14, %ymm14

        # %r11 = nj*8           : row stride of B and of C
        # %r15 = (nj & ~3)*8    : end of the part of a row handled with vectors
        # %rbx = %r15 & ~255    : end of the 32-column (8 vector) tiles
        leaq            (,%rsi,8), %r11
        movq            %rsi, %rax
        andq            $-4, %rax
        leaq            (,%rax,8), %r15
        movq            %r15, %rbx
        andq            $-256, %rbx

        movq            %r9, %r13               # %r13 = B (base)
        movq            %r8, %r12               # %r12 = A (current row)
        movq            %rcx, %r14              # %r14 = C (current row)

        testq           %rdi, %rdi
        jle             .Ldone

.Lrow:
        # ------------------ C(i,:) = beta * C(i,:) ------------------
        xorq            %rax, %rax
        cmpq            %r15, %rax
        jae             .Lscale_vec_done
.Lscale_vec:
        vmovupd         (%r14,%rax), %ymm0
        vmulpd          %ymm14, %ymm0, %ymm0
        vmovupd         %ymm0, (%r14,%rax)
        addq            $32, %rax
        cmpq            %r15, %rax
        jb              .Lscale_vec
.Lscale_vec_done:
        cmpq            %r11, %rax
        jae             .Lscale_done
.Lscale_tail:
        vmovsd          (%r14,%rax), %xmm0
        vmulsd          %xmm1, %xmm0, %xmm0
        vmovsd          %xmm0, (%r14,%rax)
        addq            $8, %rax
        cmpq            %r11, %rax
        jb              .Lscale_tail
.Lscale_done:

        # -------- C(i,:) += alpha * (A(i,:) . B(:,j)) for all j --------
        # 32-column tiles: 8 ymm accumulators, one k-stream over B.

        movq            %rbx, %rax
.Ltile32:
        cmpq            %rbx, %rax
        jae             .Ltile4_start

        movq            %rdx, %rcx              # %rcx = k counter (= nk)
        movq            %r12, %r8               # %r8 = &A[i][0]
        movq            %r13, %r9
        addq            %rax, %r9               # %r9 = &B[0][j]

        vxorpd          %ymm0, %ymm0, %ymm0
        vxorpd          %ymm1, %ymm1, %ymm1
        vxorpd          %ymm2, %ymm2, %ymm2
        vxorpd          %ymm3, %ymm3, %ymm3
        vxorpd          %ymm4, %ymm4, %ymm4
        vxorpd          %ymm5, %ymm5, %ymm5
        vxorpd          %ymm6, %ymm6, %ymm6
        vxorpd          %ymm7, %ymm7, %ymm7

.Lk32:
        vbroadcastsd    (%r8), %ymm8            # ymm8 = A[i][k]

        vmovupd         (%r9), %ymm9
        vmulpd          %ymm8, %ymm9, %ymm9
        vaddpd          %ymm0, %ymm9, %ymm0

        vmovupd         32(%r9), %ymm9
        vmulpd          %ymm8, %ymm9, %ymm9
        vaddpd          %ymm1, %ymm9, %ymm1

        vmovupd         64(%r9), %ymm9
        vmulpd          %ymm8, %ymm9, %ymm9
        vaddpd          %ymm2, %ymm9, %ymm2

        vmovupd         96(%r9), %ymm9
        vmulpd          %ymm8, %ymm9, %ymm9
        vaddpd          %ymm3, %ymm9, %ymm3

        vmovupd         128(%r9), %ymm9
        vmulpd          %ymm8, %ymm9, %ymm9
        vaddpd          %ymm4, %ymm9, %ymm4

        vmovupd         160(%r9), %ymm9
        vmulpd          %ymm8, %ymm9, %ymm9
        vaddpd          %ymm5, %ymm9, %ymm5

        vmovupd         192(%r9), %ymm9
        vmulpd          %ymm8, %ymm9, %ymm9
        vaddpd          %ymm6, %ymm9, %ymm6

        vmovupd         224(%r9), %ymm9
        vmulpd          %ymm8, %ymm9, %ymm9
        vaddpd          %ymm7, %ymm9, %ymm7

        addq            $8, %r8                 # next k of A
        addq            %r11, %r9               # next row of B
        decq            %rcx
        jnz             .Lk32

        # C(i, j : j+32) += alpha * acc
        vmulpd          %ymm10, %ymm0, %ymm0
        vaddpd          (%r14,%rax), %ymm0, %ymm0
        vmovupd         %ymm0, (%r14,%rax)

        vmulpd          %ymm10, %ymm1, %ymm1
        vaddpd          32(%r14,%rax), %ymm1, %ymm1
        vmovupd         %ymm1, 32(%r14,%rax)

        vmulpd          %ymm10, %ymm2, %ymm2
        vaddpd          64(%r14,%rax), %ymm2, %ymm2
        vmovupd         %ymm2, 64(%r14,%rax)

        vmulpd          %ymm10, %ymm3, %ymm3
        vaddpd          96(%r14,%rax), %ymm3, %ymm3
        vmovupd         %ymm3, 96(%r14,%rax)

        vmulpd          %ymm10, %ymm4, %ymm4
        vaddpd          128(%r14,%rax), %ymm4, %ymm4
        vmovupd         %ymm4, 128(%r14,%rax)

        vmulpd          %ymm10, %ymm5, %ymm5
        vaddpd          160(%r14,%rax), %ymm5, %ymm5
        vmovupd         %ymm5, 160(%r14,%rax)

        vmulpd          %ymm10, %ymm6, %ymm6
        vaddpd          192(%r14,%rax), %ymm6, %ymm6
        vmovupd         %ymm6, 192(%r14,%rax)

        vmulpd          %ymm10, %ymm7, %ymm7
        vaddpd          224(%r14,%rax), %ymm7, %ymm7
        vmovupd         %ymm7, 224(%r14,%rax)

        addq            $256, %rax
        jmp             .Ltile32

        # 4-column tiles for the columns that are left after the
        # 32-column tiles (0 .. 7 of them).
.Ltile4_start:
        movq            %rbx, %rax
.Ltile4:
        cmpq            %r15, %rax
        jae             .Lscalar_start

        movq            %rdx, %rcx
        movq            %r12, %r8
        movq            %r13, %r9
        addq            %rax, %r9

        vxorpd          %ymm0, %ymm0, %ymm0
.Lk4:
        vbroadcastsd    (%r8), %ymm8
        vmovupd         (%r9), %ymm9
        vmulpd          %ymm8, %ymm9, %ymm9
        vaddpd          %ymm0, %ymm9, %ymm0

        addq            $8, %r8
        addq            %r11, %r9
        decq            %rcx
        jnz             .Lk4

        vmulpd          %ymm10, %ymm0, %ymm0
        vaddpd          (%r14,%rax), %ymm0, %ymm0
        vmovupd         %ymm0, (%r14,%rax)

        addq            $32, %rax
        jmp             .Ltile4

        # the remaining 0..3 columns are handled with scalars
.Lscalar_start:
        movq            %r15, %rax
        cmpq            %r11, %rax
        jae             .Lrow_next
.Lscalar:
        vxorpd          %xmm2, %xmm2, %xmm2     # acc = 0
        movq            %r12, %r8
        movq            %r13, %r9
        addq            %rax, %r9
        movq            %rdx, %rcx
.Lk_scalar:
        vmovsd          (%r8), %xmm3
        vmulsd          (%r9), %xmm3, %xmm3
        vaddsd          %xmm2, %xmm3, %xmm2
        addq            $8, %r8
        addq            %r11, %r9
        decq            %rcx
        jnz             .Lk_scalar

        vmulsd          %xmm15, %xmm2, %xmm2    # alpha * acc
        vaddsd          (%r14,%rax), %xmm2, %xmm2
        vmovsd          %xmm2, (%r14,%rax)

        addq            $8, %rax
        cmpq            %r11, %rax
        jb              .Lscalar

.Lrow_next:
        leaq            (%r12,%rdx,8), %r12     # A row pointer += nk
        addq            %r11, %r14              # C row pointer += nj
        decq            %rdi
        jnz             .Lrow

.Ldone:
        vzeroupper
        popq            %r15
        popq            %r14
        popq            %r13
        popq            %r12
        popq            %rbx
        ret

        .size   gemm, .-gemm
