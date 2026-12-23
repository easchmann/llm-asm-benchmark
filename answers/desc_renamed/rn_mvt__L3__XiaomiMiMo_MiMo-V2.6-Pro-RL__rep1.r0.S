#
# void cross_accumulate(const double *b, double *v, long n,
#                       const double *K, double *u, const double *c)
#
#   u += K*b    :  u[i] += sum_j K[j*n + i] * b[j]
#   v += K^T*c  :  v[j] += sum_i K[j*n + i] * c[i]
#
# Immediate zero register: none.  All computations here use only the given
# buffers; nothing but constants is written.
#
# The i range is processed in tiles of TILE elements so that the u and c
# tiles stay hot in L1 while the matrix columns stream through.  Within one
# column the tile is consumed with AVX 4-wide vectors (unrolled x2), with a
# 4-wide and a scalar cleanup for the tail elements.
#
# SysV ABI: rdi=b  rsi=v  rdx=n  rcx=K  r8=u  r9=c
#
        .text
        .p2align 4
        .globl  cross_accumulate
        .type   cross_accumulate, @function
cross_accumulate:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $40, %rsp               # 6*8+40 = 88 -> rsp 16-byte aligned

        movq    %rcx, (%rsp)            # [rsp+0]  K base
        movq    %r8,   8(%rsp)          # [rsp+8]  u base
        movq    %r9,  16(%rsp)          # [rsp+16] c base
        movq    %rdi, %r14              # r14 = b base
        movq    %rsi, %r13              # r13 = v base
        movq    %rdx, %r12              # r12 = n
        leaq    (,%r12,8), %r10         # r10 = 8*n  (column stride in bytes)

        xorq    %r11, %r11              # r11 = i0 = 0

        .p2align 4
.Ltile:
        cmpq    %r12, %r11
        jge     .Ldone

        # m = min(512, n - i0)
        movq    %r12, %rbp
        subq    %r11, %rbp
        movq    $512, %rax
        cmpq    %rax, %rbp
        cmovg   %rax, %rbp              # rbp = m

        # tile base pointers
        movq    8(%rsp), %rax
        leaq    (%rax,%r11,8), %rax
        movq    %rax, 24(%rsp)          # [rsp+24] u tile
        movq    16(%rsp), %rax
        leaq    (%rax,%r11,8), %rax
        movq    %rax, 32(%rsp)          # [rsp+32] c tile

        # K column pointer for j = 0
        movq    (%rsp), %r15
        leaq    (%r15,%r11,8), %r15

        xorq    %rbx, %rbx              # j = 0

        .p2align 4
.Lcol:
        cmpq    %r12, %rbx
        jge     .Lcol_done

        vbroadcastsd (%r14,%rbx,8), %ymm0     # ymm0 = b[j] broadcast

        movq    24(%rsp), %rdi          # u tile  (walking)
        movq    32(%rsp), %rcx          # c tile  (walking)
        movq    %r15, %rsi              # K column tile (walking)

        movq    %rbp, %rdx
        shrq    $3, %rdx                # number of 8-element blocks
        movq    %rbp, %rax
        andq    $7, %rax                # leftover elements (0..7)

        vxorps  %ymm4, %ymm4, %ymm4     # sum accumulators for v[j]
        vxorps  %ymm5, %ymm5, %ymm5
        vxorps  %ymm6, %ymm6, %ymm6     # scalar accumulator (lane 0)

        testq   %rdx, %rdx
        jz      .Lvec4

        .p2align 4
.Lvec8:
        vmovupd (%rsi), %ymm1           # k[0:4]
        vmovupd 32(%rsi), %ymm2         # k[4:8]
        vmovupd (%rcx), %ymm3           # c[0:4]
        vmovupd 32(%rcx), %ymm7         # c[4:8]
        vmulpd  %ymm0, %ymm1, %ymm8     # k*b
        vmulpd  %ymm0, %ymm2, %ymm9
        vmovupd (%rdi), %ymm10          # u[0:4]
        vmovupd 32(%rdi), %ymm11        # u[4:8]
        vmulpd  %ymm3, %ymm1, %ymm1     # k*c
        vmulpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm10, %ymm10
        vaddpd  %ymm9, %ymm11, %ymm11
        vaddpd  %ymm1, %ymm4, %ymm4
        vaddpd  %ymm2, %ymm5, %ymm5
        vmovupd %ymm10, (%rdi)          # u += k*b
        vmovupd %ymm11, 32(%rdi)
        addq    $64, %rsi
        addq    $64, %rcx
        addq    $64, %rdi
        decq    %rdx
        jnz     .Lvec8

.Lvec4:
        cmpq    $4, %rax
        jb      .Lscal_test

        vmovupd (%rsi), %ymm1
        vmovupd (%rcx), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm8
        vmulpd  %ymm2, %ymm1, %ymm2
        vmovupd (%rdi), %ymm9
        vaddpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd %ymm9, (%rdi)
        addq    $32, %rsi
        addq    $32, %rcx
        addq    $32, %rdi
        subq    $4, %rax

.Lscal_test:
        testq   %rax, %rax
        jz      .Lreduce

        .p2align 4
.Lscal:
        vmovsd  (%rsi), %xmm1
        vmovsd  (%rcx), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm8
        vmulsd  %xmm2, %xmm1, %xmm2
        vmovsd  (%rdi), %xmm9
        vaddsd  %xmm8, %xmm9, %xmm9
        vaddsd  %xmm2, %xmm6, %xmm6
        vmovsd  %xmm9, (%rdi)
        addq    $8, %rsi
        addq    $8, %rcx
        addq    $8, %rdi
        decq    %rax
        jnz     .Lscal

        # ---------------- horizontal reduction and v[j] update -----------
.Lreduce:
        vextractf128 $1, %ymm4, %xmm8
        vextractf128 $1, %ymm5, %xmm9
        vaddpd  %xmm8, %xmm4, %xmm4     # 2 partial sums = [P0, P1] (part 1)
        vaddpd  %xmm9, %xmm5, %xmm5     # 2 partial sums = [Q0, Q1]
        vaddpd  %xmm5, %xmm4, %xmm4     # [P0+Q0, P1+Q1]
        vunpckhpd %xmm4, %xmm4, %xmm8
        vaddsd  %xmm8, %xmm4, %xmm4     # [P0+Q0+P1+Q1, 0]
        vaddsd  %xmm6, %xmm4, %xmm4     # + scalar tail accumulation
        vmovsd  (%r13,%rbx,8), %xmm8
        vaddsd  %xmm4, %xmm8, %xmm8
        vmovsd  %xmm8, (%r13,%rbx,8)    # v[j] += sum

        addq    %r10, %r15              # next K column
        incq    %rbx                    # j++
        jmp     .Lcol

.Lcol_done:
        addq    %rbp, %r11              # i0 += m
        jmp     .Ltile

.Ldone:
        vzeroupper
        addq    $40, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %rbp
        popq    %rbx
        ret

        .size   cross_accumulate, .-cross_accumulate
        .section .note.GNU-stack,"",@progbits
