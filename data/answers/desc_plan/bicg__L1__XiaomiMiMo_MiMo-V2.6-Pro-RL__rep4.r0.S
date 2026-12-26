#
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# A is n x m, row-major:  A(i,j) = A[i*m + j]
#
#   s[] = 0
#   for i in 0..n-1:
#       q[i] = sum_j A(i,j) * p[j]
#       for j in 0..m-1:  s[j] += r[i] * A(i,j)
#
        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        # 7th argument (r) lives on the stack just above the return address;
        # grab it before any push changes rsp.
        movq    8(%rsp), %r11

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r15

        # ---------------------------------------------------------------
        # Register shuffling (System V AMD64 home registers -> live map)
        #   r15 = n                (row countdown)
        #   r12 = s  (base, fixed)
        #   r13 = p  (base, fixed)
        #   rbx = A  (advancing row pointer)
        #   rsi = r  (advancing row pointer)
        #   rdi = q  (advancing row pointer)
        #   r10 = 8*m            row length in bytes
        #   r11 = 8*m & ~31      vector part of a row in bytes
        # ---------------------------------------------------------------
        movq    %rsi, %r15              # n
        movq    %rcx, %r12              # s
        movq    %r9,  %r13              # p
        movq    %rdx, %rbx              # A
        movq    %r11, %rsi              # r

        movq    %rdi, %r10
        shlq    $3,   %r10              # r10 = 8*m
        movq    %r10, %r11
        andq    $-32, %r11              # r11 = 32 * floor(m/4)   (bytes)

        movq    %r8,  %rdi              # q

        # ---------------------------------------------------------------
        # Pass 1: zero s[0..m-1]
        # ---------------------------------------------------------------
        vxorps  %ymm6, %ymm6, %ymm6

        xorq    %rax, %rax
.Lzero_vec:
        cmpq    %r11, %rax
        jae     .Lzero_vec_done
        vmovups %ymm6, (%r12,%rax)      # 4 doubles of +0.0
        addq    $32, %rax
        jmp     .Lzero_vec
.Lzero_vec_done:

.Lzero_sca:
        cmpq    %r10, %rax
        jae     .Lzero_sca_done
        vmovsd  %xmm6, (%r12,%rax)      # tail element, never past s[m-1]
        addq    $8, %rax
        jmp     .Lzero_sca
.Lzero_sca_done:

        # ---------------------------------------------------------------
        # Outer loop over the rows
        # ---------------------------------------------------------------
        testq   %r15, %r15
        jz      .Ldone

.Lrow:
        vbroadcastsd (%rsi), %ymm4      # ymm4 = r[i] in all 4 lanes
        vxorps  %ymm0, %ymm0, %ymm0     # 4-lane dot accumulator
        vxorps  %xmm7, %xmm7, %xmm7     # scalar tail dot accumulator
        xorq    %rax, %rax              # byte offset j*8 within the row

        # ----- column loop, vector part: 4 doubles per step ----------
.Lcol_vec:
        cmpq    %r11, %rax
        jae     .Lcol_vec_done

        vmovups (%rbx,%rax), %ymm1      # A(i, j..j+3)
        vmovups (%r13,%rax), %ymm2      # p(j..j+3)
        vmulpd  %ymm2, %ymm1, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0     # dot contributions

        vmovups (%r12,%rax), %ymm3      # s(j..j+3)
        vmulpd  %ymm4, %ymm1, %ymm5     # r[i] * A(i,j..j+3)
        vaddpd  %ymm5, %ymm3, %ymm3
        vmovups %ymm3, (%r12,%rax)      # store back

        addq    $32, %rax
        jmp     .Lcol_vec
.Lcol_vec_done:

        # ----- column loop, scalar tail: exactly m mod 4 elements -----
        # NOTE: VEX.128 scalar ops zero the upper 128 bits of their
        # destination ymm register, so the tail dot sum lives in xmm7,
        # never in ymm0 whose upper lanes hold live partial sums.
.Lcol_sca:
        cmpq    %r10, %rax
        jae     .Lcol_sca_done

        vmovsd  (%rbx,%rax), %xmm1      # A(i,j)
        vmovsd  (%r13,%rax), %xmm2      # p(j)
        vmulsd  %xmm2, %xmm1, %xmm5
        vaddsd  %xmm5, %xmm7, %xmm7     # tail dot contribution

        vmovsd  (%r12,%rax), %xmm3      # s(j)
        vmulsd  %xmm4, %xmm1, %xmm6     # r[i] * A(i,j)   (xmm4 lane 0)
        vaddsd  %xmm6, %xmm3, %xmm3
        vmovsd  %xmm3, (%r12,%rax)

        addq    $8, %rax
        jmp     .Lcol_sca
.Lcol_sca_done:

        # ----- reduce the dot product and store q[i] -----------------
        vextractf128 $1, %ymm0, %xmm5   # lanes 2,3
        vaddpd  %xmm5, %xmm0, %xmm5     # (0+2, 1+3)
        vhaddpd %xmm5, %xmm5, %xmm5     # horizontal sum
        vaddsd  %xmm7, %xmm5, %xmm5     # add the scalar tail part
        vmovsd  %xmm5, (%rdi)           # q[i] = ...

        # ----- next row ---------------------------------------------
        addq    %r10, %rbx              # A += m  (in elements => 8*m bytes)
        addq    $8, %rdi                # q[i] -> q[i+1]
        addq    $8, %rsi                # r[i] -> r[i+1]
        decq    %r15
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
