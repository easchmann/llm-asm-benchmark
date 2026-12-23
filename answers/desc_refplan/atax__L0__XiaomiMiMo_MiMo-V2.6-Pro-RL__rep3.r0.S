        .text
        .globl  atax
        .type   atax, @function
atax:
        # System V AMD64: rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
        # All used registers are caller-saved; the function is a leaf and never
        # touches the stack.
        #
        # r11 = n & ~3 (largest multiple of 4 not greater than n)
        # rax = r11 - 4 : limit for the loops that process 8 elements at a time
        #                 (with j a multiple of 8: j < r11-4  <=>  j+8 <= r11)
        # r10 = column index j (in elements)
        movq    %rsi, %r11
        andq    $-4, %r11
        leaq    -4(%r11), %rax

        # ------------------------- y[j] = 0 ------------------------------
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %r10, %r10
        .p2align 4
.Lclr4:
        cmpq    %r11, %r10
        jge     .Lclr1
        vmovupd %ymm0, (%r8, %r10, 8)       # y[j..j+3] = 0
        addq    $4, %r10
        jmp     .Lclr4
.Lclr1:
        cmpq    %rsi, %r10
        jge     .Lclr_done
        vmovsd  %xmm0, (%r8, %r10, 8)       # y[j] = 0
        addq    $1, %r10
        jmp     .Lclr1
.Lclr_done:

        # ------------------------ main row loop --------------------------
.Lrow:
        testq   %rdi, %rdi
        jz      .Ldone

        # ---- tmp[i] = sum_j A[i][j] * x[j] ----
        # 4-lane accumulators: ymm1 (even slots), ymm4 (odd slots)
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm4, %ymm4, %ymm4
        xorq    %r10, %r10
        .p2align 4
.Ldot8:
        cmpq    %rax, %r10
        jge     .Ldot8_end
        vmovupd (%rdx, %r10, 8), %ymm0         # A[i][j..j+3]
        vmovupd (%rcx, %r10, 8), %ymm2         # x[j..j+3]
        vmulpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd 32(%rdx, %r10, 8), %ymm5       # A[i][j+4..j+7]
        vmovupd 32(%rcx, %r10, 8), %ymm2       # x[j+4..j+7]
        vmulpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        addq    $8, %r10
        jmp     .Ldot8
.Ldot8_end:
        vaddpd  %ymm4, %ymm1, %ymm1            # merge the two accumulators
.Ldot4:
        cmpq    %r11, %r10
        jge     .Ldot4_end
        vmovupd (%rdx, %r10, 8), %ymm0
        vmovupd (%rcx, %r10, 8), %ymm2
        vmulpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm1, %ymm1
        addq    $4, %r10
        jmp     .Ldot4
.Ldot4_end:
        # horizontal reduction of ymm1 -> xmm1[0]
        vextractf128 $1, %ymm1, %xmm2          # xmm2 = [c d]
        vaddpd  %xmm2, %xmm1, %xmm1            # xmm1 = [a+c, b+d]
        vpermilpd $1, %xmm1, %xmm2             # xmm2 = [b+d, a+c]
        vaddsd  %xmm2, %xmm1, %xmm1            # xmm1[0] = total
.Ldot1:
        cmpq    %rsi, %r10
        jge     .Ldot1_end
        vmovsd  (%rdx, %r10, 8), %xmm2
        vmovsd  (%rcx, %r10, 8), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        addq    $1, %r10
        jmp     .Ldot1
.Ldot1_end:
        vmovsd  %xmm1, (%r9)                   # tmp[i] = sum
        vbroadcastsd (%r9), %ymm3              # ymm3 = [s s s s]

        # ---- y[j] += A[i][j] * tmp[i] ----
        xorq    %r10, %r10
        .p2align 4
.Ly8:
        cmpq    %rax, %r10
        jge     .Ly8_end
        vmovupd (%rdx, %r10, 8), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        vaddpd  (%r8, %r10, 8), %ymm0, %ymm0
        vmovupd %ymm0, (%r8, %r10, 8)
        vmovupd 32(%rdx, %r10, 8), %ymm5
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  32(%r8, %r10, 8), %ymm5, %ymm5
        vmovupd %ymm5, 32(%r8, %r10, 8)
        addq    $8, %r10
        jmp     .Ly8
.Ly8_end:
.Ly4:
        cmpq    %r11, %r10
        jge     .Ly4_end
        vmovupd (%rdx, %r10, 8), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        vaddpd  (%r8, %r10, 8), %ymm0, %ymm0
        vmovupd %ymm0, (%r8, %r10, 8)
        addq    $4, %r10
        jmp     .Ly4
.Ly4_end:
.Ly1:
        cmpq    %rsi, %r10
        jge     .Ly1_end
        vmovsd  (%rdx, %r10, 8), %xmm0
        vmulsd  %xmm1, %xmm0, %xmm0            # xmm1 still holds s
        vaddsd  (%r8, %r10, 8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r8, %r10, 8)
        addq    $1, %r10
        jmp     .Ly1
.Ly1_end:

        leaq    (%rdx, %rsi, 8), %rdx          # next row of A (8*n bytes)
        addq    $8, %r9                        # tmp[i+1]
        subq    $1, %rdi
        jmp     .Lrow

.Ldone:
        vzeroupper                             # required by the ABI after AVX
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
