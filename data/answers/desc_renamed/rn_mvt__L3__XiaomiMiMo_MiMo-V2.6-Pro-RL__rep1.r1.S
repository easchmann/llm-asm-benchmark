#
# void cross_accumulate(const double *b, double *v, long n,
#                       const double *K, double *u, const double *c)
#
#   u += K*b    :  u[i] += sum_j K[j*n + i] * b[j]
#   v += K^T*c  :  v[j] += sum_i K[j*n + i] * c[i]
#
# SysV ABI: rdi=b  rsi=v  rdx=n  rcx=K  r8=u  r9=c
#
# Outer loop over j (columns of K).  For each column we walk the
# column's n contiguous entries once:
#     u[k] += Kcol[k] * b[j]
#     acc   += Kcol[k] * c[k]
# and then v[j] += acc.
#
        .text
        .globl  cross_accumulate
        .type   cross_accumulate, @function
cross_accumulate:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                # keep rsp 16-byte aligned

        movq    %rdi, %r12              # r12 = b
        movq    %rsi, %r15              # r15 = &v[j] (walking)
        movq    %rdx, %r13              # r13 = n
        movq    %rcx, %r11              # r11 = &K[j*n] (walking)
        movq    %r8,  %rbp              # rbp = u
        movq    %r9,  %rbx              # rbx = c
        xorq    %r10, %r10              # r10 = j
        leaq    (,%r13,8), %r14         # r14 = 8*n  (column stride)

        .p2align 4
.Lcol:
        cmpq    %r13, %r10
        jge     .Ldone

        # ymm0 = broadcast b[j]
        vbroadcastsd (%r12,%r10,8), %ymm0

        movq    %r11, %rsi              # Kcol walker
        movq    %rbp, %rdi              # u walker
        movq    %rbx, %rcx              # c walker

        vxorps  %ymm4, %ymm4, %ymm4     # vector accumulator for <Kcol, c>
        vxorps  %ymm7, %ymm7, %ymm7     # scalar tail accumulator

        # vector part: (n / 4) iterations of 4 elements
        movq    %r13, %rdx
        shrq    $2, %rdx
        testq   %rdx, %rdx
        jz      .Ltail

        .p2align 4
.Lvec:
        vmovupd (%rsi), %ymm1           # k[0:4]
        vmovupd (%rcx), %ymm2           # c[0:4]
        vmovupd (%rdi), %ymm3           # u[0:4]
        vmulpd  %ymm0, %ymm1, %ymm5     # k*b[j]
        vmulpd  %ymm2, %ymm1, %ymm6     # k*c
        vaddpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm6, %ymm4, %ymm4
        vmovupd %ymm3, (%rdi)
        addq    $32, %rsi
        addq    $32, %rdi
        addq    $32, %rcx
        decq    %rdx
        jnz     .Lvec

        # scalar tail: (n % 4) elements
.Ltail:
        movq    %r13, %rdx
        andq    $3, %rdx
        testq   %rdx, %rdx
        jz      .Lreduce

.Ltailloop:
        vmovsd  (%rsi), %xmm1
        vmovsd  (%rcx), %xmm2
        vmovsd  (%rdi), %xmm3
        vmulsd  %xmm0, %xmm1, %xmm5
        vmulsd  %xmm2, %xmm1, %xmm6
        vaddsd  %xmm5, %xmm3, %xmm3
        vaddsd  %xmm6, %xmm7, %xmm7
        vmovsd  %xmm3, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        addq    $8, %rcx
        decq    %rdx
        jnz     .Ltailloop

        # horizontal reduce ymm4 into xmm8, add tail sum, then v[j] += .
.Lreduce:
        vextractf128 $1, %ymm4, %xmm8
        vaddpd  %xmm8, %xmm4, %xmm8     # {P0+P2, P1+P3}
        vunpckhpd %xmm8, %xmm8, %xmm9   # {P1+P3, P1+P3}
        vaddsd  %xmm9, %xmm8, %xmm8     # P0+P1+P2+P3
        vaddsd  %xmm7, %xmm8, %xmm8     # + tail sum
        vmovsd  (%r15), %xmm9
        vaddsd  %xmm8, %xmm9, %xmm9
        vmovsd  %xmm9, (%r15)           # v[j] += .

        addq    %r14, %r11              # next K column
        addq    $8,  %r15               # next v
        incq    %r10
        jmp     .Lcol

.Ldone:
        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   cross_accumulate, .-cross_accumulate
        .section .note.GNU-stack,"",@progbits
