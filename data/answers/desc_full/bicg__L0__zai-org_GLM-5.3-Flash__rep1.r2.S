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
# GNU assembler, AT&T syntax, x86-64 System V.
# Runtime sizes m, n >= 1. Uses AVX/AVX2 (no AVX-512).
#
# Fix vs. previous version: the s-zeroing loop previously used the same
# register (%r10) that held m, destroying m before the main loop. The
# zeroing loop now uses %rdi as its counter while m is kept in %r10.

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
    sub   $8, %rsp            # keep stack 16-byte aligned

    # args:  m = %rdi, n = %rsi, A = %rdx, s = %rcx, q = %r8, p = %r9,
    #        r = 8(%rsp at entry) = 64(%rsp now)
    mov   %rdi, %r10          # r10 = m (saved; rdi reused as zero counter)
    mov   %rdx, %r11          # r11 = current row pointer into A (walks A linearly)
    mov   %r8,  %r12          # r12 = q output pointer
    mov   %rcx, %rbp          # rbp = s base
    mov   64(%rsp), %r15      # r15 = r pointer
    mov   %rcx, %rbx          # rbx = zeroing pointer for s

    # ---- zero s[0..m-1] (counter is %rdi, NOT %r10) ----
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
    vxorpd %xmm0, %xmm0, %xmm0     # zero q[i] accumulator (VEX.128 zeroes upper lanes too)
    vbroadcastsd (%r15), %ymm4     # ymm4 = r[i] broadcast to all 4 lanes
    add   $8, %r15
    mov   %r9,  %r13               # r13 = p pointer (restarts per row)
    mov   %rbp, %r14               # r14 = s pointer (restarts per row)
    mov   %r10, %rcx               # rcx = j counter (m)
.Linner:
    cmp   $4, %rcx
    jb    .Linner_tail
    # process 4 columns with AVX
    vmovupd (%r11), %ymm1          # ymm1 = A[i*m+j .. j+3]
    vmulpd %ymm1, %ymm4, %ymm2     # ymm2 = r[i] * A(...)
    vmovupd (%r14), %ymm3          # ymm3 = s[j .. j+3]
    vaddpd %ymm2, %ymm3, %ymm3     # ymm3 = s[j..] + r[i]*A[..]
    vmovupd %ymm3, (%r14)          # store back s[j .. j+3]
    vmovupd (%r13), %ymm2          # ymm2 = p[j .. j+3]
    vmulpd %ymm2, %ymm1, %ymm2     # ymm2 = A[..] * p[..]
    vaddpd %ymm2, %ymm0, %ymm0     # acc += A[..] * p[..]
    add   $32, %r11
    add   $32, %r14
    add   $32, %r13
    sub   $4, %rcx
    jmp   .Linner
.Linner_tail:
    test  %rcx, %rcx
    je    .Lrow_done
    # scalar tail (0..3 remaining columns)
    vmovsd (%r11), %xmm1           # xmm1 = A[i*m+j]
    vmulsd %xmm1, %xmm4, %xmm2     # xmm2 = r[i] * A[i*m+j]   (xmm4 lane 0 = r[i])
    vmovsd (%r14), %xmm3           # xmm3 = s[j]
    vaddsd %xmm2, %xmm3, %xmm3     # xmm3 = s[j] + r[i]*A[i*m+j]
    vmovsd %xmm3, (%r14)           # store s[j]
    vmovsd (%r13), %xmm2           # xmm2 = p[j]
    vmulsd %xmm2, %xmm1, %xmm2     # xmm2 = A[i*m+j] * p[j]
    vaddsd %xmm2, %xmm0, %xmm0     # acc += A[i*m+j] * p[j]
    add   $8, %r11
    add   $8, %r14
    add   $8, %r13
    dec   %rcx
    jmp   .Linner_tail
.Lrow_done:
    # horizontal sum of the 4-lane accumulator ymm0 -> q[i]
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = (d2, d3)
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = (d0+d2, d1+d3)
    vunpckhpd %xmm0, %xmm0, %xmm1  # xmm1 = (d1+d3, d1+d3)
    vaddsd  %xmm0, %xmm1, %xmm0    # xmm0 = d0+d1+d2+d3
    vmovsd  %xmm0, (%r12)          # q[i] = acc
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
