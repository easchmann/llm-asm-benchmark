# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# for (long i = 0; i < m; i++) s[i] = 0.0;
# for (long i = 0; i < n; i++) {
#     q[i] = 0.0;
#     for (long j = 0; j < m; j++) {
#         s[j] += r[i] * A[i*m + j];
#         q[i] += A[i*m + j] * p[j];
#     }
# }
#
# GNU assembler, AT&T syntax, x86-64 System V.  Uses AVX/AVX2 (no AVX-512).
#
# Fix vs. previous version: VEX.128-encoded instructions ZERO the upper
# 128 bits of their destination register.  The scalar tail loop previously
# accumulated q via vaddsd with %xmm0 as destination, which wiped the
# per-chunk partial sums sitting in lanes 2 and 3 of %ymm0 left there by
# the vector body of the same row.  That corrupted q exactly when
# m % 4 != 0 AND the vector body had run at least once
# (m%4==0 -> no tail -> passed; m<4 -> accumulator still zero -> passed;
#  mixed case -> wrong).  The scalar tail now accumulates into a separate
# register, %xmm5, merged with the vector result after the reduction.

    .text
    .globl bicg
    .type  bicg, @function
bicg:
    push  %rbp
    push  %rbx
    push  %r12
    push  %r13
    push  %r14
    push  %r15
    sub   $8, %rsp              # 7th arg (r) now at 64(%rsp)

    # args: m = %rdi, n = %rsi, A = %rdx, s = %rcx, q = %r8, p = %r9,
    #       r = 64(%rsp)
    mov   %rdi, %r10            # r10 = m (saved; %rdi reused as counter)
    mov   %rdx, %r11            # r11 = walks A linearly (n*m elements)
    mov   %r8,  %r12            # r12 = q write cursor
    mov   %rcx, %rbp            # rbp = s base
    mov   64(%rsp), %r15        # r15 = r read cursor
    mov   %rcx, %rbx            # rbx = s zeroing cursor

    # ---- zero s[0..m-1]; counter is %rdi so %r10 still holds m ----
    vxorpd %xmm0, %xmm0, %xmm0
.Lzero4:
    cmp   $4, %rdi
    jb    .Lzero_tail
    vmovupd %ymm0, (%rbx)
    add   $32, %rbx
    sub   $4, %rdi
    jmp   .Lzero4
.Lzero_tail:
    test  %rdi, %rdi
    je    .Lzero_done
    vmovsd %xmm0, (%rbx)
    add   $8, %rbx
    dec   %rdi
    jmp   .Lzero_tail
.Lzero_done:

    # ---- main loop over rows i = 0..n-1 ----
.Louter:
    test  %rsi, %rsi
    je    .Ldone
    vxorpd %xmm0, %xmm0, %xmm0     # ymm0 = 4-lane q[i] accumulator
    vxorpd %xmm5, %xmm5, %xmm5     # xmm5 = scalar-tail q[i] accumulator
    vbroadcastsd (%r15), %ymm4     # ymm4 = r[i] in all lanes
    add   $8, %r15
    mov   %r9,  %r13               # r13 = p cursor (restarts per row)
    mov   %rbp, %r14               # r14 = s cursor (restarts per row)
    mov   %r10, %rcx               # rcx = j counter (m)
.Linner:
    cmp   $4, %rcx
    jb    .Linner_tail
    vmovupd (%r11), %ymm1          # ymm1 = A[i*m+j .. j+3]
    vmulpd %ymm1, %ymm4, %ymm2     # r[i] * A
    vmovupd (%r14), %ymm3          # s[j .. j+3]
    vaddpd %ymm2, %ymm3, %ymm3     # s + r[i]*A
    vmovupd %ymm3, (%r14)          # store s[j .. j+3]
    vmovupd (%r13), %ymm2          # p[j .. j+3]
    vmulpd %ymm2, %ymm1, %ymm2     # A * p
    vaddpd %ymm2, %ymm0, %ymm0     # q accumulator += A * p
    add   $32, %r11
    add   $32, %r14
    add   $32, %r13
    sub   $4, %rcx
    jmp   .Linner
.Linner_tail:
    test  %rcx, %rcx
    je    .Lrow_done
    vmovsd (%r11), %xmm1           # A[i*m+j]
    vmulsd %xmm1, %xmm4, %xmm2     # r[i] * A   (xmm4 lane0 = r[i])
    vmovsd (%r14), %xmm3           # s[j]
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r14)           # s[j] += r[i]*A[i*m+j]
    vmovsd (%r13), %xmm2           # p[j]
    vmulsd %xmm2, %xmm1, %xmm2     # A * p
    vaddsd %xmm2, %xmm5, %xmm5     # accumulate into xmm5 (separate reg!)
    add   $8, %r11
    add   $8, %r14
    add   $8, %r13
    dec   %rcx
    jmp   .Linner_tail
.Lrow_done:
    # horizontal sum of the 4-lane accumulator ymm0 -> single double
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = (d0+d2 already? no: = lanes 2,3)
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = (l0+l2, l1+l3)
    vunpckhpd %xmm0, %xmm0, %xmm1  # xmm1 = (l1+l3, l1+l3)
    vaddsd  %xmm0, %xmm1, %xmm0    # lane0 = l0+l1+l2+l3
    vaddsd  %xmm5, %xmm0, %xmm0    # add scalar-tail accumulator
    vmovsd  %xmm0, (%r12)          # q[i] = total
    add   $8, %r12
    dec   %rsi
    jmp   .Louter
.Ldone:
    vzeroupper
    add   $8, %rsp
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbx
    pop   %rbp
    ret
    .size bicg, .-bicg
